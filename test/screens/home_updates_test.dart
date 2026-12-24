import 'dart:convert';

import 'package:art_kubus/services/backend_api_service.dart';
import 'package:art_kubus/services/http_client_factory.dart';
import 'package:art_kubus/screens/home_screen.dart';
import 'package:art_kubus/models/recent_activity.dart';
import 'package:art_kubus/providers/recent_activity_provider.dart';
import 'package:art_kubus/widgets/home/home_parts.dart';
import 'package:art_kubus/widgets/home/home_activity.dart';
import 'package:art_kubus/screens/home_updates_screen.dart';
import 'package:art_kubus/core/place_navigation.dart';
import 'package:provider/provider.dart';
import '../support/product_surface_harness.dart';
import 'package:art_kubus/models/user_profile.dart';
import 'package:art_kubus/widgets/home/home_updates.dart';
import 'package:art_kubus/widgets/common/kubus_icon.dart';
import 'package:art_kubus/l10n/app_localizations.dart';
import 'package:art_kubus/widgets/navigation/kubus_place.dart';
import 'package:art_kubus/services/notification_handler.dart';
import 'package:art_kubus/utils/notification_navigation.dart';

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
      final previous = FlutterError.onError;
      final errors = await pumpProductSurface(tester,
          child: updates
              ? const HomeUpdatesScreen()
              : const Scaffold(body: HomeActivity()),
          extraProviders: [
            ChangeNotifierProvider<RecentActivityProvider>.value(value: p)
          ]);
      FlutterError.onError = previous;
      expect(errors, isEmpty);
      final l = AppLocalizations.of(tester.element(find.byType(HomeMessage)))!;
      String status() =>
          tester.widget<HomeMessage>(find.byType(HomeMessage)).text;
      expect(status(), l.commonLoading);
      p.isLoading = false;
      p.update();
      await tester.pump();
      expect(
          status(),
          updates
              ? l.homeNoNotificationsTitle
              : l.homeNoRecentActivityDescription);
      p.error = 'test unavailable';
      p.update();
      await tester.pump();
      expect(status(),
          updates ? l.homeUnableToLoadNotificationsTitle : l.commonDidNotLoad);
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

  testWidgets('Updates keeps cached rows and labels a failed list as stale',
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
    final errors = await pumpProductSurface(
      tester,
      child: const HomeUpdatesScreen(),
      extraProviders: [
        ChangeNotifierProvider<RecentActivityProvider>.value(value: provider),
      ],
    );
    expect(errors, isEmpty);

    final l = AppLocalizations.of(tester.element(find.byType(HomeMessage)))!;
    expect(find.text(l.homeNotificationsMayBeOutOfDate), findsOneWidget);
    expect(find.text(l.homeNoNotificationsTitle), findsNothing);
    expect(find.text('Cached comment'), findsOneWidget);
    expect(find.text(l.commonRetry), findsOneWidget);
  });

  testWidgets('stale Updates hint and Retry fit at 320 px with 2x text',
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
    final errors = await pumpProductSurface(
      tester,
      child: const HomeUpdatesScreen(),
      size: const Size(320, 900),
      textScale: 2,
      extraProviders: [
        ChangeNotifierProvider<RecentActivityProvider>.value(value: provider),
      ],
    );

    final context = tester.element(find.byType(HomeMessage).first);
    final l = AppLocalizations.of(context)!;
    expect(errors, isEmpty);
    expect(find.text(l.homeNotificationsMayBeOutOfDate), findsOneWidget);
    expect(find.text(l.commonRetry), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  for (final (locale, expected) in <(Locale, String)>[
    (
      const Locale('en'),
      'You might not see the latest notifications here yet.',
    ),
    (
      const Locale('sl'),
      'Tu morda še ne vidiš najnovejših obvestil.',
    ),
  ]) {
    testWidgets(
        'stale notification hint uses consulted copy in '
        '${locale.languageCode}', (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          locale: locale,
          home: Builder(
            builder: (context) => Text(
              AppLocalizations.of(context)!.homeNotificationsMayBeOutOfDate,
            ),
          ),
        ),
      );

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
    final handler = NotificationHandler();
    final errors = await pumpProductSurface(
      tester,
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
    addTearDown(() => handler.onNavigate = null);
    expect(errors, isEmpty);

    await tester.tap(find.text('Open notification'));
    await tester.pumpAndSettle();

    expect(find.byType(HomeUpdatesScreen), findsOneWidget);
    expect(find.text('Unread notification'), findsOneWidget);
    expect(provider.activities.single.isRead, isFalse);
    expect(provider.markCalls, 0);
  });

  testWidgets('Home notification fallback opens Updates', (tester) async {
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
    final errors = await pumpProductSurface(
      tester,
      child: const HomeScreen(),
      extraProviders: [
        ChangeNotifierProvider<RecentActivityProvider>.value(value: provider),
      ],
    );
    expect(errors, isEmpty);

    await tester.tap(find.byTooltip('Notifications'));
    await tester.pumpAndSettle();

    expect(find.byType(HomeUpdatesScreen), findsOneWidget);
    expect(find.text('Home unread notification'), findsOneWidget);
    expect(provider.activities.single.isRead, isFalse);
    expect(provider.markCalls, 0);
    expect(tester.takeException(), isNull);
  });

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
          find.byWidgetPredicate(
              (w) => w is KubusIcon && w.glyph == KubusGlyph.refresh)
        ]) {
          await tester.ensureVisible(target);
          await tester.pumpAndSettle();
          await tester.tap(target);
          await tester.pumpAndSettle();
        }
        expect(actions, ['mark', 'preferences', 'item', 'refresh']);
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
  testWidgets('real categories persist only the field that was changed',
      (tester) async {
    NotificationPreferenceSettings? next;
    await tester.pumpWidget(surface(UpdatePreferences(
        const NotificationPreferenceSettings(), (v) => next = v)));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Community notifications', findRichText: true));
    expect(next!.community, isFalse);
    expect(next!.art, isTrue);
    expect(next!.enabled, isTrue);
  });
}
