// Notification texts and the AR-in-a-browser page (small pages S12, S31; faults F1 to F4).
import 'dart:io';

import 'package:art_kubus/l10n/app_localizations.dart';
import 'package:art_kubus/l10n/app_localizations_sl.dart';
import 'package:art_kubus/providers/collab_provider.dart';
import 'package:art_kubus/providers/notification_provider.dart';
import 'package:art_kubus/providers/profile_provider.dart';
import 'package:art_kubus/providers/themeprovider.dart';
import 'package:art_kubus/screens/download_app_screen.dart';
import 'package:art_kubus/services/push_notification_service.dart';
import 'package:art_kubus/utils/app_language.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:url_launcher_platform_interface/link.dart';
import 'package:url_launcher_platform_interface/url_launcher_platform_interface.dart';

class _NoLauncher extends UrlLauncherPlatform {
  @override
  LinkDelegate? get linkDelegate => null;

  @override
  Future<bool> launchUrl(String url, LaunchOptions options) async => false;
}

/// What the phone's menu on a page of the AR tab reads.
List<ChangeNotifierProvider> _shell(ThemeProvider themes) => [
      ChangeNotifierProvider<ThemeProvider>.value(value: themes),
      ChangeNotifierProvider<ProfileProvider>(create: (_) => ProfileProvider()),
      ChangeNotifierProvider<NotificationProvider>(
          create: (_) => NotificationProvider()),
      ChangeNotifierProvider<CollabProvider>(create: (_) => CollabProvider()),
    ];

void main() {
  setUp(() => SharedPreferences.setMockInitialValues(<String, Object>{}));

  test('an accepted offer and a sale speak Slovene, without emoji', () {
    for (final (type, title, body) in [
      (
        'offer_accepted',
        'Tvoja ponudba je sprejeta',
        'Tvoja ponudba za »Srebrna študija« je sprejeta'
      ),
      ('sale_completed', 'Prodano', 'Prodano: »Srebrna študija«, 4.5 SOL'),
    ]) {
      final copy = PushNotificationService.tradingNotificationCopy(
          AppLocalizationsSl(),
          type: type,
          artworkTitle: 'Srebrna študija',
          amount: 4.5)!;
      expect(copy.title, title);
      expect(copy.body, body);
    }
  });

  test('a title keeps its quotation marks; AR events are named in Slovene', () {
    final sl = AppLocalizationsSl();
    final offer = PushNotificationService.tradingNotificationCopy(
        lookupAppLocalizations(const Locale('en')),
        type: 'offer_accepted',
        artworkTitle: 'Silver study',
        amount: 4.5)!;
    expect(offer.body, 'Your offer for "Silver study" was accepted');
    expect(File('lib/l10n/app_sl.arb').readAsStringSync(),
        contains('"pushChannelArEventsName": "Dogodki v AR"'));
    expect(sl.localeName, 'sl');
  });

  testWidgets('a releases page that cannot be opened is said, with its address',
      (tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final previous = UrlLauncherPlatform.instance;
    UrlLauncherPlatform.instance = _NoLauncher();
    addTearDown(() => UrlLauncherPlatform.instance = previous);
    final themes = ThemeProvider();
    await tester.pumpWidget(MultiProvider(
      providers: _shell(themes),
      child: MaterialApp(
        theme: themes.lightTheme,
        supportedLocales: AppLocalizations.supportedLocales,
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        home: const DownloadAppScreen(),
      ),
    ));
    await tester.pump(const Duration(seconds: 2));
    final l10n = lookupAppLocalizations(const Locale('en'));
    final notice =
        l10n.downloadAppCouldNotOpenStoreToast('${DownloadAppScreen.releases}');
    expect(find.text(notice), findsNothing);
    await tester.tap(find.text(l10n.downloadTestBuildButton));
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    expect(find.text(notice), findsOneWidget);
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump(const Duration(seconds: 10));
  });

  test('reward and invitation notices carry an id Android accepts', () async {
    TestWidgetsFlutterBinding.ensureInitialized();
    AndroidFlutterLocalNotificationsPlugin.registerWith();
    debugDefaultTargetPlatformOverride = TargetPlatform.android;
    const channel = MethodChannel('dexterous.com/flutter/local_notifications');
    final calls = <MethodCall>[];
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(channel, (call) async {
      calls.add(call);
      return null;
    });
    final service = PushNotificationService()
      ..permissionGrantedForTesting = true;
    try {
      await service.showRewardNotification(
          title: 'Reward', amount: 4, reasonCode: 'masterwork');
      await service.showCollabInviteNotification(
        inviteId: 'invite-1',
        entityType: 'event',
        entityId: 'event-1',
        role: 'member',
        inviterName: 'Ana',
      );
      expect(calls.where((c) => c.method == 'show'), hasLength(2));
    } finally {
      service.permissionGrantedForTesting = false;
      messenger.setMockMethodCallHandler(channel, null);
      debugDefaultTargetPlatformOverride = null;
    }
  });

  test('the phone lists a channel in the app language and renames an old one',
      () async {
    TestWidgetsFlutterBinding.ensureInitialized();
    AndroidFlutterLocalNotificationsPlugin.registerWith();
    debugDefaultTargetPlatformOverride = TargetPlatform.android;
    const channel = MethodChannel('dexterous.com/flutter/local_notifications');
    final calls = <MethodCall>[];
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(channel, (call) async {
      calls.add(call);
      return null;
    });
    final service = PushNotificationService()
      ..permissionGrantedForTesting = true;
    AppLanguage.code = 'sl';
    try {
      await service.showFollowerNotification(userId: 'u1', userName: 'Ana');
      final sent = calls.lastWhere((c) => c.method == 'show').arguments
          as Map<Object?, Object?>;
      final android = sent['platformSpecifics']! as Map<Object?, Object?>;
      expect(android['channelName'], 'Sledilci');
      expect(android['channelDescription'], 'Novi ljudje, ki ti sledijo.');
      expect(android['channelAction'],
          AndroidNotificationChannelAction.update.index);
    } finally {
      service.permissionGrantedForTesting = false;
      AppLanguage.code = 'en';
      messenger.setMockMethodCallHandler(channel, null);
      debugDefaultTargetPlatformOverride = null;
    }
  });

  test('no channel name or description is written into the service', () {
    final source =
        File('lib/services/push_notification_service.dart').readAsStringSync();
    expect(source, isNot(matches(RegExp(r"channelDescription:\s*'"))));
    final blocks = RegExp(r"AndroidNotificationDetails\(\s*'[a-z_]+',\s*'");
    expect(source, isNot(matches(blocks)));
  });

  for (final (language, word, button, stay) in [
    ('en', 'View in AR', 'Get the test build', 'Continue browsing'),
    ('sl', 'Poglej v AR', 'Prenesi preizkusno različico', 'Nadaljuj brskanje'),
  ]) {
    for (final (width, scale) in [(390.0, 1.0), (1440.0, 1.0), (320.0, 2.0)]) {
      testWidgets('AR in a browser, $language $width x$scale', (tester) async {
        tester.view.physicalSize = Size(width, 844);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.reset);
        final themes = ThemeProvider();
        await tester.pumpWidget(MultiProvider(
          providers: _shell(themes),
          child: MaterialApp(
            theme: themes.lightTheme,
            locale: Locale(language),
            supportedLocales: AppLocalizations.supportedLocales,
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            builder: (context, child) => MediaQuery(
              data: MediaQuery.of(context)
                  .copyWith(textScaler: TextScaler.linear(scale)),
              child: child!,
            ),
            home: const DownloadAppScreen(),
          ),
        ));
        await tester.pump(const Duration(seconds: 2));
        expect(tester.takeException(), isNull);
        expect(find.byIcon(Icons.qr_code), findsNothing);
        expect(find.byIcon(Icons.apple), findsNothing);
        expect(find.bySemanticsLabel(RegExp(word)), findsWidgets);
        await tester.scrollUntilVisible(find.text(button), 200,
            scrollable: find.byType(Scrollable).first);
        expect(find.text(button), findsOneWidget);
        await tester.scrollUntilVisible(find.text(stay), 200,
            scrollable: find.byType(Scrollable).first);
        expect(find.text(stay), findsOneWidget);
        // Nothing on the page is set under 15 px (family floor).
        for (final label in [button, stay]) {
          final drawn = tester.widget<RichText>(find.descendant(
              of: find.text(label), matching: find.byType(RichText)));
          expect(drawn.text.style!.fontSize, greaterThanOrEqualTo(15),
              reason: label);
        }
      });
    }
  }
}
