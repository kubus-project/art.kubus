import 'dart:convert';

import 'package:art_kubus/services/backend_api_service.dart';
import 'package:art_kubus/services/http_client_factory.dart';
import 'package:art_kubus/screens/home_screen.dart';
import 'package:art_kubus/models/recent_activity.dart';
import 'package:art_kubus/providers/app_mode_provider.dart';
import 'package:art_kubus/config/config.dart';
import 'package:art_kubus/providers/profile_provider.dart';
import 'package:art_kubus/providers/promotion_provider.dart';
import 'package:art_kubus/providers/recent_activity_provider.dart';
import 'package:art_kubus/widgets/home/home_parts.dart';
import 'package:art_kubus/widgets/home/home_activity.dart';
import 'package:art_kubus/screens/home_updates_screen.dart';
import 'package:art_kubus/core/place_navigation.dart';
import 'package:art_kubus/utils/notification_navigation.dart';
import 'package:provider/provider.dart';
import '../support/account_session_fixture.dart';
import '../support/product_surface_harness.dart';
import 'package:art_kubus/models/user_profile.dart';
import 'package:art_kubus/widgets/home/home_updates.dart';
import 'package:art_kubus/widgets/common/kubus_icon.dart';
import 'package:art_kubus/widgets/common/kubus_check_square.dart';
import 'package:art_kubus/widgets/common/kubus_square_title.dart';
import 'package:art_kubus/widgets/common/kubus_empty_state.dart';
import 'package:art_kubus/widgets/common/settings_check.dart';
import 'package:art_kubus/l10n/app_localizations.dart';
import 'package:art_kubus/utils/kubus_family_tokens.dart';
import 'package:art_kubus/widgets/navigation/kubus_family_header.dart';
import 'package:art_kubus/widgets/navigation/kubus_place.dart';
import 'package:art_kubus/widgets/navigation/kubus_island_mount.dart';
import 'package:art_kubus/services/notification_handler.dart';
import 'package:art_kubus/services/public_fallback_service.dart';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

Widget surface(Widget child, {double scale = 1, String locale = 'en'}) =>
    MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        locale: Locale(locale),
        home: Builder(
            builder: (context) => MediaQuery(
                data: MediaQuery.of(context).copyWith(
                    disableAnimations: true,
                    textScaler: TextScaler.linear(scale)),
                child: Scaffold(body: SingleChildScrollView(child: child)))));

class _Recent extends RecentActivityProvider {
  int calls = 0;
  @override
  bool isLoading = true;
  @override
  bool initialized = false;
  @override
  String? error;
  @override
  List<RecentActivity> activities = [];
  @override
  Future<void> refresh({bool force = false}) async {
    calls++;
  }

  // Lately repeats only the reads that failed.
  @override
  Future<void> retryFailedReads() async {
    calls++;
  }

  int markCalls = 0;
  @override
  Future<void> markAllNotificationsReadLocally() async {
    markCalls++;
  }

  void update() => notifyListeners();
}

class _OfflineAppMode extends AppModeProvider {
  @override
  bool get isIpfsFallbackMode => true;
}

class _UnrestorableUpdatesApi implements BackendApiService {
  @override
  Future<void> loadAuthToken() async {}

  @override
  Future<bool> restoreExistingSession({
    bool allowRefresh = true,
    String? expectedBrowserSessionToken,
  }) async =>
      false;

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

UserProfile _signedInProfile(String accountId) => UserProfile(
      id: 'profile-$accountId',
      userId: accountId,
      walletAddress: '',
      username: accountId,
      displayName: accountId,
      bio: '',
      avatar: '',
      createdAt: DateTime.utc(2026),
      updatedAt: DateTime.utc(2026),
    );

void main() {
  testWidgets('a user HomeEntry title keeps plain text styling',
      (tester) async {
    final errors = await pumpProductSurface(
      tester,
      child: HomeRow(HomeEntry('kubus gallery', () {})),
    );

    expect(errors, isEmpty);
    final title = tester.widget<Text>(find.text('kubus gallery'));
    expect(title.style?.fontStyle, isNot(FontStyle.italic));
    expect(title.style?.fontWeight, isNot(FontWeight.w800));
  });

  for (final updates in [true, false]) {
    testWidgets(
        'empty, loading and retry with live provider changes for ${updates ? "Updates" : "Lately"}',
        (tester) async {
      final p = _Recent();
      addTearDown(p.dispose);
      final previous = FlutterError.onError;
      final errors = await pumpProductSurface(tester,
          child: updates
              ? const HomeUpdatesScreen()
              : const Scaffold(body: HomeActivity()),
          signedInProfile: updates ? _signedInProfile('updates-owner') : null,
          extraProviders: [
            ChangeNotifierProvider<RecentActivityProvider>.value(value: p)
          ]);
      FlutterError.onError = previous;
      expect(errors, isEmpty);
      final localizationsTarget =
          updates ? find.byType(HomeUpdatesScreen) : find.byType(HomeMessage);
      final l = AppLocalizations.of(tester.element(localizationsTarget))!;
      String? status() {
        final messages = find.byType(HomeMessage);
        return messages.evaluate().isEmpty
            ? null
            : tester.widget<HomeMessage>(messages.first).text;
      }

      expect(status(), l.commonLoading);
      p.isLoading = false;
      p.initialized = true;
      p.update();
      await tester.pump();
      if (updates) {
        expect(status(), isNull);
        expect(find.byType(KubusEmptyState), findsOneWidget);
        expect(find.text(l.homeNoNotificationsTitle), findsOneWidget);
        expect(find.text(l.commonOpenMap), findsOneWidget);
      } else {
        expect(status(), l.homeNoRecentActivityDescription);
      }
      if (updates) {
        p.initialized = false;
        p.update();
        await tester.pump();
        expect(status(), l.commonLoading);
        p.initialized = true;
        p.update();
        await tester.pump();
        expect(status(), isNull);
        expect(find.byType(KubusEmptyState), findsOneWidget);
      }
      p.error = 'test unavailable';
      p.update();
      await tester.pump();
      // R61 and R69: a failed read uses the common failure line, never empty copy.
      expect(status(), l.commonDidNotLoad);
      expect(find.text(l.homeNoNotificationsTitle), findsNothing);
      final count = p.calls;
      await tester.tap(find.text(l.commonRetry));
      expect(p.calls, count + 1);
      p.error = null;
      p.activities = [
        RecentActivity(
            id: 'test',
            category: ActivityCategory.like,
            title: 'Ana',
            description: 'Liked',
            timestamp: DateTime.now(),
            isRead: true)
      ];
      p.update();
      await tester.pump();
      expect(find.textContaining('Ana', findRichText: true), findsOneWidget);
      if (updates) {
        expect(status(), l.homeBoardAllRead);
        expect(find.text(l.homeMarkAllReadButton), findsNothing);
      }
    });
  }

  testWidgets('guest Updates uses the empty page and sign-in action',
      (tester) async {
    final provider = _Recent()
      ..isLoading = false
      ..initialized = true;
    addTearDown(provider.dispose);
    final previous = FlutterError.onError;
    final errors = await pumpProductSurface(
      tester,
      child: const HomeUpdatesScreen(),
      routes: <String, WidgetBuilder>{
        '/sign-in': (_) => const Scaffold(body: Text('sign-in destination')),
      },
      extraProviders: [
        ChangeNotifierProvider<RecentActivityProvider>.value(value: provider),
      ],
    );
    FlutterError.onError = previous;
    expect(errors, isEmpty);

    final l = AppLocalizations.of(
      tester.element(find.byType(HomeUpdatesScreen)),
    )!;
    final message = find.text(l.communityUpdatesSignIn);
    final signIn = find.text(l.commonSignIn);
    expect(message, findsOneWidget);
    expect(signIn, findsOneWidget);
    expect(find.byType(KubusEmptyState), findsOneWidget);
    expect(
      find.byWidgetPredicate(
        (widget) =>
            widget is KubusSquareTitle && widget.title == l.homeBoardUpdates,
      ),
      findsOneWidget,
    );
    expect(find.text(l.homeNoNotificationsTitle), findsNothing);
    expect(find.byTooltip(l.commonRefresh), findsNothing);
    expect(find.bySemanticsLabel(l.commonRefresh), findsNothing);

    await tester.ensureVisible(signIn);
    await tester.pump();
    await tester.tap(signIn);
    await tester.pumpAndSettle();
    expect(find.text('sign-in destination'), findsOneWidget);
  });

  for (final scale in const <double>[1, 1.3, 2]) {
    testWidgets(
        'guest Updates keeps its real action above the island at x$scale',
        (tester) async {
      final provider = _Recent()
        ..isLoading = false
        ..initialized = true;
      addTearDown(provider.dispose);
      final errors = await pumpProductSurface(
        tester,
        child: const HomeUpdatesScreen(),
        size: const Size(360, 669),
        textScale: scale,
        routes: <String, WidgetBuilder>{
          '/sign-in': (_) => const Scaffold(body: Text('sign-in destination')),
        },
        extraProviders: [
          ChangeNotifierProvider<RecentActivityProvider>.value(value: provider),
        ],
      );
      expect(errors, isEmpty);
      final l = AppLocalizations.of(
        tester.element(find.byType(HomeUpdatesScreen)),
      )!;
      final action = find.text(l.commonSignIn);
      final island = find.byType(KubusPhoneIsland);
      expect(find.byType(KubusEmptyState), findsOneWidget);
      expect(action.hitTestable(), findsOneWidget);
      expect(island, findsOneWidget);
      expect(
          tester.getRect(action).bottom, lessThan(tester.getRect(island).top));

      await tester.tap(action);
      await tester.pumpAndSettle();
      expect(find.text('sign-in destination'), findsOneWidget);
    });
  }

  testWidgets('unrestorable signed-in session shows failed read and Retry',
      (tester) async {
    AccountSessionFixture.start(accountId: 'updates-owner');
    addTearDown(AccountSessionFixture.end);
    final profile = ProfileProvider()
      ..setCurrentUser(_signedInProfile('updates-owner'));
    final provider = RecentActivityProvider(
      backendApiService: _UnrestorableUpdatesApi(),
      localNotificationsReader: () async => <Map<String, dynamic>>[],
      localReadStateReader: (_) async => <String>{},
      recentActionsReader: (_) async => <Map<String, dynamic>>[],
    )..bindProfileProvider(profile);
    addTearDown(() {
      provider.dispose();
      profile.dispose();
    });

    await provider.initialize(force: true);
    final previous = FlutterError.onError;
    final errors = await pumpProductSurface(
      tester,
      child: const HomeUpdatesScreen(),
      profileProvider: profile,
      extraProviders: [
        ChangeNotifierProvider<RecentActivityProvider>.value(value: provider),
      ],
    );
    FlutterError.onError = previous;
    expect(errors, isEmpty);

    final l = AppLocalizations.of(
      tester.element(find.byType(HomeMessage).first),
    )!;
    expect(find.text(l.commonDidNotLoad), findsOneWidget);
    final retry = find.text(l.commonRetry);
    expect(retry, findsOneWidget);
    expect(
        find.ancestor(
            of: retry,
            matching:
                find.byWidgetPredicate((widget) => widget is HomeMessage)),
        findsOneWidget);
    expect(find.text(l.homeNoNotificationsTitle), findsNothing);
  });

  testWidgets('offline Updates offers Retry and reads again', (tester) async {
    final provider = _Recent()
      ..isLoading = false
      ..initialized = true;
    addTearDown(provider.dispose);
    final mode = _OfflineAppMode();
    addTearDown(mode.dispose);
    final previous = FlutterError.onError;
    final errors = await pumpProductSurface(
      tester,
      child: const HomeUpdatesScreen(),
      signedInProfile: _signedInProfile('updates-owner'),
      extraProviders: [
        ChangeNotifierProvider<RecentActivityProvider>.value(value: provider),
        ChangeNotifierProvider<AppModeProvider>.value(value: mode),
      ],
    );
    FlutterError.onError = previous;
    expect(errors, isEmpty);

    final l = AppLocalizations.of(
      tester.element(find.byType(HomeUpdatesScreen)),
    )!;
    expect(find.text(l.commonOffline), findsOneWidget);
    expect(find.text(l.homeNoNotificationsTitle), findsNothing);
    // Offline is left only after several good answers: Retry asks for them.
    final fallback = PublicFallbackService();
    await fallback.resetForTesting();
    var asked = 0;
    fallback.bindHttpClient(MockClient((_) async {
      asked++;
      return http.Response('{"writable":true,"databaseRole":"primary"}', 200);
    }));
    addTearDown(fallback.resetForTesting);
    for (var i = 0; i < AppConfig.backendOutageFailureThreshold; i++) {
      fallback.recordBackendFailure();
    }
    expect(fallback.isIpfsFallbackMode, isTrue);
    final before = provider.calls;
    await tester.tap(find.text(l.commonRetry));
    await tester.pump(const Duration(seconds: 1));
    await tester.pump(const Duration(seconds: 1));
    expect(asked, AppConfig.backendRecoverySuccessThreshold);
    expect(fallback.isIpfsFallbackMode, isFalse);
    expect(provider.calls, before + 1);
    await fallback.resetForTesting();
  });

  testWidgets('Updates keeps cached rows under the failed-read message',
      (tester) async {
    final provider = _Recent()
      ..isLoading = false
      ..error = 'notification read failed'
      ..activities = [
        RecentActivity(
          id: 'cached-notice',
          category: ActivityCategory.comment,
          title: 'Cached comment',
          description: 'A cached update',
          timestamp: DateTime.now(),
          isRead: false,
        ),
      ];
    addTearDown(provider.dispose);
    final previous = FlutterError.onError;
    final errors = await pumpProductSurface(
      tester,
      child: const HomeUpdatesScreen(),
      signedInProfile: _signedInProfile('updates-owner'),
      extraProviders: [
        ChangeNotifierProvider<RecentActivityProvider>.value(value: provider),
      ],
    );
    FlutterError.onError = previous;
    expect(errors, isEmpty);

    final l = AppLocalizations.of(tester.element(find.byType(HomeMessage)))!;
    // R61 and R69: failed refreshes keep rows below the common failure line.
    expect(find.text(l.commonDidNotLoad), findsOneWidget);
    expect(find.text(l.homeNotificationsMayBeOutOfDate), findsNothing);
    expect(find.text(l.homeNoNotificationsTitle), findsNothing);
    expect(find.text('Cached comment'), findsOneWidget);
    expect(
      tester.getTopLeft(find.text(l.commonDidNotLoad)).dy,
      lessThan(tester.getTopLeft(find.text('Cached comment')).dy),
    );
    expect(find.text(l.commonRetry), findsOneWidget);
  });

  testWidgets('failed Updates line and Retry fit at 320 px with 2x text',
      (tester) async {
    final provider = _Recent()
      ..isLoading = false
      ..error = 'notification read failed'
      ..activities = [
        RecentActivity(
          id: 'cached-notice',
          category: ActivityCategory.comment,
          title: 'Cached comment',
          description: 'A cached update',
          timestamp: DateTime.now(),
          isRead: false,
        ),
      ];
    addTearDown(provider.dispose);
    final previous = FlutterError.onError;
    final errors = await pumpProductSurface(
      tester,
      child: const HomeUpdatesScreen(),
      size: const Size(320, 900),
      textScale: 2,
      signedInProfile: _signedInProfile('updates-owner'),
      extraProviders: [
        ChangeNotifierProvider<RecentActivityProvider>.value(value: provider),
      ],
    );

    final context = tester.element(find.byType(HomeMessage).first);
    final l = AppLocalizations.of(context)!;
    FlutterError.onError = previous;
    expect(errors, isEmpty);
    // R61 and R69 replace the stale hint with the common failed-read line.
    expect(find.text(l.commonDidNotLoad), findsOneWidget);
    expect(find.text(l.commonRetry), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  for (final (locale, expected) in <(Locale, String)>[
    (
      const Locale('en'),
      'This did not load.',
    ),
    (
      const Locale('sl'),
      'To se ni naložilo.',
    ),
  ]) {
    testWidgets(
        'failed Updates line uses common localized copy in '
        '${locale.languageCode}', (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          locale: locale,
          home: Builder(
            builder: (context) => Text(
              AppLocalizations.of(context)!.commonDidNotLoad,
            ),
          ),
        ),
      );

      // R61 and R69 name the shared failure line for failed reads.
      expect(find.text(expected), findsOneWidget);
    });
  }

  testWidgets('notification place opens Updates without marking items read',
      (tester) async {
    final provider = _Recent()
      ..isLoading = false
      ..activities = [
        RecentActivity(
          id: 'unread-notice',
          category: ActivityCategory.comment,
          title: 'Unread notice',
          description: 'A new comment',
          timestamp: DateTime.now(),
          isRead: false,
        ),
      ];
    addTearDown(provider.dispose);
    final previous = FlutterError.onError;
    final errors = await pumpProductSurface(
      tester,
      child: Builder(
        builder: (context) => Scaffold(
          body: TextButton(
            onPressed: () =>
                openPlaceOnPhone(context, KubusPlace.notifications),
            child: const Text('Open notifications'),
          ),
        ),
      ),
      extraProviders: [
        ChangeNotifierProvider<RecentActivityProvider>.value(value: provider)
      ],
    );
    FlutterError.onError = previous;
    expect(errors, isEmpty);

    await tester.tap(find.text('Open notifications'));
    await tester.pumpAndSettle();

    expect(find.byType(HomeUpdatesScreen), findsOneWidget);
    expect(provider.activities.single.isRead, isFalse);
    expect(provider.markCalls, 0);
  });

  testWidgets('notification deep link opens Updates without marking read',
      (tester) async {
    final provider = _Recent()
      ..isLoading = false
      ..activities = [
        RecentActivity(
          id: 'unread-deep-link',
          category: ActivityCategory.comment,
          title: 'Unread notification',
          description: 'A new comment',
          timestamp: DateTime.now(),
          isRead: false,
        ),
      ];
    addTearDown(provider.dispose);
    final handler = NotificationHandler();
    final previous = FlutterError.onError;
    final errors = await pumpProductSurface(
      tester,
      signedInProfile: _signedInProfile('updates-owner'),
      child: Builder(builder: (context) {
        handler.onNavigate = (destination) {
          NotificationNavigation.dispatch(context, destination);
        };
        return Scaffold(
          body: TextButton(
            onPressed: () => handler.handleNotificationPayloadForTesting(
              jsonEncode({
                'type': 'direct_message',
                'conversationId': 'thread-1',
              }),
            ),
            child: const Text('Open notification'),
          ),
        );
      }),
      extraProviders: [
        ChangeNotifierProvider<RecentActivityProvider>.value(value: provider),
      ],
    );
    FlutterError.onError = previous;
    addTearDown(() => handler.onNavigate = null);
    expect(errors, isEmpty);

    await tester.tap(find.text('Open notification'));
    await tester.pumpAndSettle();

    expect(find.byType(HomeUpdatesScreen), findsOneWidget);
    expect(find.text('Unread notification'), findsOneWidget);
    expect(provider.activities.single.isRead, isFalse);
    expect(provider.markCalls, 0);
  });

  for (final locale in const <Locale>[Locale('en'), Locale('sl')]) {
    testWidgets('Home updates entry matches its page title $locale',
        (tester) async {
      final api = BackendApiService();
      api.setHttpClient(MockClient((request) async => http.Response(
            jsonEncode({
              'success': true,
              'data': request.url.path == '/api/community/posts'
                  ? <Object>[]
                  : {
                      'events': <Object>[],
                      'posts': <Object>[],
                      'rails': <Object>[]
                    },
            }),
            200,
            headers: const {'content-type': 'application/json'},
          )));
      addTearDown(() => api.setHttpClient(createPlatformHttpClient()));
      final provider = _Recent()
        ..isLoading = false
        ..activities = [
          RecentActivity(
            id: 'home-unread',
            category: ActivityCategory.comment,
            title: 'Home unread notification',
            description: 'A new comment',
            timestamp: DateTime.now(),
            isRead: false,
          ),
        ];
      addTearDown(provider.dispose);
      final previous = FlutterError.onError;
      final errors = await pumpProductSurface(
        tester,
        locale: locale,
        child: const HomeScreen(),
        signedInProfile: _signedInProfile('updates-owner'),
        extraProviders: [
          ChangeNotifierProvider<RecentActivityProvider>.value(value: provider),
        ],
      );
      FlutterError.onError = previous;
      expect(errors, isEmpty);

      final l10n =
          AppLocalizations.of(tester.element(find.byType(HomeScreen)))!;
      final bell = find.byTooltip(l10n.homeBoardUpdates);
      expect(bell, findsOneWidget);
      expect(KubusPlace.notifications.label(l10n), l10n.homeBoardUpdates);
      expect(tester.getSemantics(bell).label, startsWith(l10n.homeBoardUpdates),
          reason: 'the unread count may follow the destination name');

      await tester.tap(bell);
      await tester.pumpAndSettle();

      expect(find.byType(HomeUpdatesScreen), findsOneWidget);
      expect(
        find.byWidgetPredicate(
          (widget) =>
              widget is KubusSquareTitle &&
              widget.title == l10n.homeBoardUpdates,
        ),
        findsOneWidget,
      );
      expect(find.text('Home unread notification'), findsOneWidget);
      expect(provider.activities.single.isRead, isFalse);
      expect(provider.markCalls, 0);
      expect(tester.takeException(), isNull);
    });
  }

  for (final width in [320.0, 390.0, 820.0, 1440.0]) {
    for (final scale in [1.0, 2.0]) {
      testWidgets(
          'Updates groups, marks, opens and refreshes at $width / $scale',
          (tester) async {
        tester.view.devicePixelRatio = 1;
        tester.view.physicalSize = Size(width, 2000);
        addTearDown(tester.view.reset);
        final now = DateTime(2026, 6, 12, 16);
        final actions = <String>[];
        await tester.pumpWidget(MaterialApp(
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
            home: Builder(
                builder: (context) => MediaQuery(
                    data: MediaQuery.of(context).copyWith(
                        disableAnimations: true,
                        textScaler: TextScaler.linear(scale)),
                    child: Scaffold(
                        body: UpdatesLayout(
                            body: UpdateList([
                              for (final i in [8, 2, 0])
                                UpdateEntry(
                                    'Very long name with many more words $i',
                                    now.subtract(Duration(days: i)),
                                    KubusGlyph.like,
                                    i > 0,
                                    () => actions.add('item'))
                            ], now, (d) => 'time'),
                            preferences: UpdatePreferences(
                                const NotificationPreferenceSettings(), (v) {}),
                            back: () => actions.add('back'),
                            openPreferences: () => actions.add('preferences'),
                            mark: () => actions.add('mark'),
                            refresh: () async {
                              actions.add('refresh');
                            }))))));
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        expect(find.byType(UpdatePreferences), findsNothing,
            reason: 'desktop notification settings start on demand');
        expect(tester.getTopLeft(find.text('Today')).dy,
            lessThan(tester.getTopLeft(find.text('This week')).dy));
        expect(tester.getTopLeft(find.text('Earlier')).dy,
            greaterThan(tester.getTopLeft(find.text('This week')).dy));
        for (final target in [
          find.text('Mark all read'),
          find.byWidgetPredicate(
              (w) => w is KubusIcon && w.glyph == KubusGlyph.settings),
          find.text('Very long name with many more words 0'),
        ]) {
          await tester.ensureVisible(target);
          await tester.pump();
          await tester.tap(target);
          await tester.pumpAndSettle();
        }
        expect(actions, ['mark', 'preferences', 'item']);
        // The list refreshes itself and by pulling; no lone icon for it.
        expect(
            find.byWidgetPredicate(
                (w) => w is KubusIcon && w.glyph == KubusGlyph.refresh),
            findsNothing);
      });
    }
  }

  testWidgets('Updates can reveal notification settings on demand',
      (tester) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(1440, 1000);
    addTearDown(tester.view.reset);
    await tester.pumpWidget(MaterialApp(
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      home: Scaffold(
        body: UpdatesLayout(
          body: const Text('updates'),
          preferences:
              UpdatePreferences(const NotificationPreferenceSettings(), (_) {}),
          showPreferences: true,
          back: () {},
          openPreferences: () {},
          mark: null,
          refresh: null,
        ),
      ),
    ));
    await tester.pumpAndSettle();
    expect(find.byType(UpdatePreferences), findsOneWidget);
    // The first drawing of a wide page stands on its word's edge, 40 px down.
    final drawn = tester.getTopLeft(find.byWidgetPredicate(
        (w) => w is KubusIcon && w.glyph == KubusGlyph.settings));
    expect(drawn.dx, closeTo(KubusGrid.forWidth(1440).titleX, .1));
    expect(drawn.dy, closeTo(KubusFamilySquare.top + 12, .1));
    expect(tester.getTopLeft(find.text('updates')).dx,
        closeTo(KubusGrid.forWidth(1440).readingX, .1));
  });
  testWidgets('a choice about promotions stands only while there are any',
      (tester) async {
    Future<void> show(bool open) async {
      await tester.pumpWidget(ChangeNotifierProvider<PromotionProvider>(
        key: ValueKey(open),
        create: (_) => _Promotions(open),
        child: surface(
            UpdatePreferences(const NotificationPreferenceSettings(), (_) {})),
      ));
      await tester.pumpAndSettle();
    }

    final l = lookupAppLocalizations(const Locale('en'));
    final choice = find.text(l.settingsInAppNotificationsPromotionTitle);
    await show(false);
    expect(find.text(l.settingsInAppNotificationsArtTitle), findsOneWidget);
    expect(choice, findsNothing);
    await show(true);
    expect(choice, AppConfig.web3Enabled ? findsOneWidget : findsNothing);
  });

  testWidgets('notification rows share Settings order and geometry',
      (tester) async {
    await tester.pumpWidget(surface(UpdatePreferences(
        const NotificationPreferenceSettings(), (_) {},
        heading: false)));
    await tester.pumpAndSettle();
    final l =
        AppLocalizations.of(tester.element(find.byType(UpdatePreferences)))!;
    final labels = <String>[
      l.settingsInAppNotificationsMasterTitle,
      l.settingsInAppNotificationsArtTitle,
      l.settingsInAppNotificationsCommunityTitle,
      if (AppConfig.allowsDestination(AppDestination.governance))
        l.settingsInAppNotificationsDaoTitle,
      l.settingsInAppNotificationsArtistHubTitle,
      l.settingsInAppNotificationsInstitutionHubTitle,
      l.settingsInAppNotificationsAccountTitle,
    ];
    final rows = find.byType(SettingsCheck);
    expect(rows, findsNWidgets(labels.length));
    for (var index = 0; index < labels.length; index++) {
      final label = find.text(labels[index], findRichText: true);
      expect(label, findsOneWidget);
      final row = find.ancestor(of: label, matching: rows).first;
      final rect = tester.getRect(row);
      expect(rect.height, greaterThanOrEqualTo(48));
      if (index > 0) {
        expect(
          rect.top,
          closeTo(tester.getRect(rows.at(index - 1)).bottom + 8, 1),
        );
      }
    }
  });

  testWidgets('preference retry asks the provider to replay its pending save',
      (tester) async {
    int retried = 0;
    await tester.pumpWidget(surface(UpdatePreferences(
        const NotificationPreferenceSettings(), (_) => fail('unexpected write'),
        error: true, retry: () => retried++)));
    await tester.pumpAndSettle();
    await tester.tap(find.byType(HomeLink));
    expect(retried, 1);
  });

  testWidgets('update rows use 17 px text, 15 px time and spoken unread',
      (tester) async {
    final semantics = tester.ensureSemantics();
    final now = DateTime(2026, 12, 25, 12);
    var opened = 0;
    await tester.pumpWidget(surface(UpdateList(
      <UpdateEntry>[
        UpdateEntry(
          'Ana',
          now,
          KubusGlyph.like,
          false,
          () => opened++,
          id: 'unread-row',
          description: 'A new response',
        ),
      ],
      now,
      (_) => 'Just now',
    )));

    final title = tester.widget<Text>(find.text('Ana'));
    final description = tester.widget<Text>(find.text('A new response'));
    final time = tester.widget<Text>(find.text('Just now'));
    expect(title.style?.fontSize, 17);
    expect(title.style?.fontWeight, FontWeight.w800);
    expect(description.style?.fontSize, 17);
    expect(time.style?.fontSize, 15);
    expect(
      find.byWidgetPredicate(
        (widget) =>
            widget is SizedBox && widget.width == 13 && widget.height == 13,
      ),
      findsOneWidget,
    );
    final row = find.byKey(const ValueKey<String>('update:unread-row'));
    expect(tester.getSemantics(row).label, contains('unread'));
    // A row takes its own height and opens on a tap.
    expect(tester.getSize(row).height, inInclusiveRange(55, 260));
    await tester.tap(row);
    expect(opened, 1);
    semantics.dispose();
  });

  testWidgets('real categories persist only the field that was changed',
      (tester) async {
    NotificationPreferenceSettings? next;
    await tester.pumpWidget(surface(UpdatePreferences(
        const NotificationPreferenceSettings(), (v) => next = v)));
    await tester.pumpAndSettle();
    expect(find.byType(KubusCheckSquare), findsWidgets,
        reason: 'R60.1 requires the family square with a tick for on/off rows');
    expect(find.byType(Switch), findsNothing);
    await tester.tap(find.text('Community notifications', findRichText: true));
    expect(next!.community, isFalse);
    expect(next!.art, isTrue);
    expect(next!.enabled, isTrue);
  });
}

class _Promotions extends PromotionProvider {
  _Promotions(this._open);
  final bool _open;

  @override
  bool get isOpen => _open;
}
