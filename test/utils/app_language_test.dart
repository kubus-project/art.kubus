import 'dart:async';
import 'dart:convert';

import 'package:art_kubus/l10n/app_localizations_sl.dart';
import 'package:art_kubus/providers/collectibles_provider.dart';
import 'package:art_kubus/providers/locale_provider.dart';
import 'package:art_kubus/providers/notification_provider.dart';
import 'package:art_kubus/services/account_identity.dart';
import 'package:art_kubus/services/backend_api_service.dart';
import 'package:art_kubus/services/nft_minting_service.dart';
import 'package:art_kubus/services/push_notification_service.dart';
import 'package:art_kubus/services/share/share_deep_link_parser.dart';
import 'package:art_kubus/services/share/share_types.dart';
import 'package:art_kubus/utils/app_language.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart' show Locale;
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../helpers/secure_storage_absent.dart';
import '../support/account_session_fixture.dart';

void main() {
  final binding = TestWidgetsFlutterBinding.ensureInitialized();
  installEmptySecureStorage();
  final sl = AppLocalizationsSl();

  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    binding.platformDispatcher.localeTestValue = const Locale('en');
  });

  tearDown(() {
    AppLanguage.code = 'en';
    binding.platformDispatcher.clearLocaleTestValue();
  });

  test('any way of writing a language resolves to sl or en', () {
    for (final raw in ['sl', 'SL', 'sl-SI', 'sl_SI', ' Sl ']) {
      expect(AppLanguage.resolve(raw), 'sl', reason: raw);
    }
    for (final raw in [null, '', 'en', 'de', 'slv']) {
      expect(AppLanguage.resolve(raw), 'en', reason: '$raw');
    }
  });

  test('LocaleProvider sets the language in force before it notifies',
      () async {
    final seen = <String>[];
    final locale = LocaleProvider();
    addTearDown(locale.dispose);
    locale.addListener(() => seen.add(AppLanguage.code));

    await locale.initialize(overrideLanguageCode: 'sl');
    await locale.setLanguageCode('en');
    await locale.setLanguageCode('sl', mustStore: true);
    await locale.initialize(overrideLanguageCode: 'en');

    expect(seen, ['sl', 'en', 'sl', 'en']);
  });

  test('a collectibles notice follows the app, not the device', () async {
    AppLanguage.code = 'sl';
    final provider = CollectiblesProvider();
    addTearDown(provider.dispose);

    await expectLater(
      provider.listCollectibleForSale(collectibleId: 'none', price: '1'),
      throwsStateError,
    );

    expect(provider.error, contains(sl.collectiblesItemNotFound));
  });

  test('a minting notice follows the app, not the device', () async {
    AppLanguage.code = 'sl';

    final result = await NFTMintingService().mintNFT(
      artworkId: 'art-1',
      artworkTitle: 'Artwork',
      artistName: 'Ana',
      ownerAddress: 'owner',
      seriesId: 'no-such-series',
    );

    expect(result.error, contains(sl.archiveObjectSeriesNotFound));
  });

  /// A native notification platform. The shown notices are returned; [hold]
  /// makes the permission read wait.
  (List<Map<Object?, Object?>>, void Function(Completer<void>?)) platform() {
    AndroidFlutterLocalNotificationsPlugin.registerWith();
    debugDefaultTargetPlatformOverride = TargetPlatform.android;
    const channel = MethodChannel('dexterous.com/flutter/local_notifications');
    final shown = <Map<Object?, Object?>>[];
    binding.defaultBinaryMessenger.setMockMethodCallHandler(channel,
        (call) async {
      if (call.method == 'show') {
        shown.add(call.arguments! as Map<Object?, Object?>);
        return null;
      }
      return call.method == 'getNotificationAppLaunchDetails' ? null : true;
    });
    // The permission plugin's answer for "granted" is 1.
    const permissions =
        MethodChannel('flutter.baseflow.com/permissions/methods');
    Completer<void>? held;
    binding.defaultBinaryMessenger.setMockMethodCallHandler(permissions,
        (_) async {
      await held?.future;
      return 1;
    });
    final push = PushNotificationService()
      ..permissionGrantedForTesting = true
      ..deviceNotificationEnabledForTesting = () async => true;
    addTearDown(() {
      push
        ..permissionGrantedForTesting = false
        ..deviceNotificationEnabledForTesting = null;
      binding.defaultBinaryMessenger.setMockMethodCallHandler(channel, null);
      binding.defaultBinaryMessenger
          .setMockMethodCallHandler(permissions, null);
      debugDefaultTargetPlatformOverride = null;
    });
    return (shown, (completer) => held = completer);
  }

  /// Delivers [payload] and runs [meanwhile] while permission is being read.
  Future<void> deliver(
    NotificationProvider provider,
    Map<String, dynamic> payload,
    void Function(Completer<void>?) hold,
    FutureOr<void> Function() meanwhile,
  ) async {
    final gate = Completer<void>();
    hold(gate);
    final delivery = provider.handleIncomingNotification(payload);
    await pumpEventQueue();
    await meanwhile();
    hold(null);
    gate.complete();
    await delivery;
  }

  const comment = <String, dynamic>{
    'type': 'comment',
    'commentPreview': 'Lep kip',
  };

  test('a notice held at permission is not shown to the next account',
      () async {
    final (shown, hold) = platform();
    final api = BackendApiService();
    addTearDown(() => api.setAuthTokenForTesting(null));
    final notices = <String, int>{};
    for (final meanwhile
        in <String, Future<void> Function(NotificationProvider)>{
      'unchanged': (_) async {},
      'another account': (_) async {
        api.setAuthTokenForTesting(
            AccountSessionFixture.jwt(accountId: 'account-b'));
        AccountIdentity.notifyListenersChanged();
      },
      'another recipient': (provider) async =>
          provider.setAuthenticatedSessionForTesting(accountId: 'account-b'),
      'disposed': (provider) async => provider.dispose(),
    }.entries) {
      api.setAuthTokenForTesting(
          AccountSessionFixture.jwt(accountId: 'account-a'));
      final provider = NotificationProvider()
        ..setAuthenticatedSessionForTesting(accountId: 'account-a');
      shown.clear();

      await deliver(
        provider,
        <String, dynamic>{
          ...comment,
          // Only the recipient case names one, so each check stands alone.
          if (meanwhile.key == 'another recipient')
            'recipientUserId': 'account-a',
        },
        hold,
        () => meanwhile.value(provider),
      );

      notices[meanwhile.key] = shown.length;
      if (meanwhile.key != 'disposed') provider.dispose();
    }
    expect(notices, <String, int>{
      'unchanged': 1,
      'another account': 0,
      'another recipient': 0,
      'disposed': 0,
    });
    debugDefaultTargetPlatformOverride = null;
  });

  test('a notice held at permission speaks one language', () async {
    final (shown, hold) = platform();
    for (final (from, to) in [('en', 'sl'), ('sl', 'en')]) {
      AppLanguage.code = from;
      final provider = NotificationProvider();
      shown.clear();

      await deliver(provider, comment, hold, () => AppLanguage.code = to);

      final copy = PushNotificationService.communityInteractionCopy(
        AppLanguage.texts,
        type: 'comment',
        actorName: '',
        comment: 'Lep kip',
      );
      expect((
        shown.single['title'],
        shown.single['body']
      ), (
        copy.title,
        copy.body
      ), reason: to);
      provider.dispose();
    }
    debugDefaultTargetPlatformOverride = null;
  });

  test('a live notification follows the app, not the device', () async {
    final (shown, _) = platform();
    AppLanguage.code = 'sl';
    final provider = NotificationProvider();
    addTearDown(provider.dispose);

    await provider.handleIncomingNotification(<String, dynamic>{
      'id': 'reward-1',
      'type': 'reward',
    });
    debugDefaultTargetPlatformOverride = null;

    expect(jsonEncode(shown.single['title']),
        jsonEncode(sl.notificationRecognitionRecordedTitle));
  });

  test('public addresses keep their words in both languages', () {
    const words = <ShareEntityType, (String, String)>{
      ShareEntityType.post: ('posts', 'objave'),
      ShareEntityType.artwork: ('artworks', 'umetnine'),
      ShareEntityType.marker: ('map', 'zemljevid'),
      ShareEntityType.event: ('events', 'dogodki'),
      ShareEntityType.exhibition: ('exhibitions', 'razstave'),
      ShareEntityType.profile: ('profiles', 'profili'),
      ShareEntityType.nft: ('collectibles', 'zbirateljski-predmeti'),
      ShareEntityType.collection: ('collections', 'zbirke'),
      ShareEntityType.institution: ('institutions', 'institucije'),
    };
    expect(words.keys.toSet(), ShareEntityType.values.toSet());
    for (final MapEntry(key: type, value: (en, slWord)) in words.entries) {
      expect(type.publicPath(' a b ', 'en'), '/en/$en/a%20b');
      expect(type.publicPath(' a b ', 'sl'), '/sl/$slWord/a%20b');
      expect(type.publicPath('x', 'de'), '/en/$en/x');
      for (final language in ['en', 'sl']) {
        final intent = const ShareDeepLinkCodec()
            .parseIntent(Uri.parse(type.publicPath('a%/ b', language)));
        expect((intent?.type.name, intent?.id), (type.name, 'a%/ b'),
            reason: '$type $language');
      }
    }
  });
}
