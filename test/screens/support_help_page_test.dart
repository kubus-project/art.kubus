// The Help page as composed for 0.8.10 (R57): the cube stair, the second level
// on a phone, and a draft that stays with the account that wrote it.
import 'dart:async';
import 'dart:convert';

import 'package:art_kubus/core/mobile_shell_registry.dart';
import 'package:art_kubus/core/place_navigation.dart';
import 'package:art_kubus/l10n/app_localizations.dart';
import 'package:art_kubus/models/user_profile.dart';
import 'package:art_kubus/providers/main_tab_provider.dart';
import 'package:art_kubus/providers/profile_provider.dart';
import 'package:art_kubus/providers/support_center_provider.dart';
import 'package:art_kubus/screens/support_center_screen.dart';
import 'package:art_kubus/services/backend_api_service.dart';
import 'package:art_kubus/utils/kubus_date_format.dart';
import 'package:art_kubus/widgets/common/kubus_square_title.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../support/signed_in_profile.dart';
import '../support/support_page_fixture.dart';
import '../support/qa_font_loader.dart';

Future<void> _settle(WidgetTester tester) async {
  for (var i = 0; i < 12; i++) {
    await tester.pump(const Duration(milliseconds: 60));
  }
}

Future<void> _press(WidgetTester tester, Finder finder) async {
  await tester.ensureVisible(finder);
  await _settle(tester);
  await tester.tap(finder);
  await _settle(tester);
}

Finder _cube(SupportSection section) =>
    find.byKey(ValueKey<String>('cube:support-${section.name}'));

String _title(WidgetTester tester) =>
    tester.widget<KubusSquareTitle>(find.byType(KubusSquareTitle).last).title;

Future<void> _pump(
  WidgetTester tester, {
  Size size = const Size(390, 844),
  SupportCenterProvider? support,
  ProfileProvider? profile,
  List<Map<String, Object?>> tickets = const [],
  Locale? locale,
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  BackendApiService().setHttpClient(MockClient((request) async {
    // One request by id carries its conversation; the list does not.
    final one = tickets
        .where((ticket) => request.url.path.endsWith('/${ticket['id']}'));
    return http.Response(
        jsonEncode(
            {'success': true, 'data': one.isEmpty ? tickets : one.first}),
        200,
        headers: {'content-type': 'application/json'});
  }));
  await tester.pumpWidget(MultiProvider(
    providers: [
      ChangeNotifierProvider<SupportCenterProvider>.value(
          value: support ?? SupportCenterProvider(supportEnabled: true)),
      ChangeNotifierProvider(create: (_) => MainTabProvider()),
      ...islandProviders(profile: profile),
    ],
    child: MaterialApp(
      locale: locale,
      supportedLocales: AppLocalizations.supportedLocales,
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      home: Builder(
        builder: (context) => TextButton(
          onPressed: () => Navigator.of(context).push(MaterialPageRoute<void>(
              builder: (_) => const SupportCenterScreen())),
          child: const Text('open help'),
        ),
      ),
    ),
  ));
  await _press(tester, find.text('open help'));
}

/// Answers at once with nothing stored. Unmocked, the session read waits out
/// its timeout in widget tests and the request list never loads.
const _secureStorage =
    MethodChannel('plugins.it_nomads.com/flutter_secure_storage');

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(_secureStorage, (call) async => null);
    BackendApiService().resetCredentialStoreForTesting();
  });
  tearDown(() => BackendApiService().setAuthTokenForTesting(null));

  testWidgets('on a phone a part is a second level and Back returns to Help',
      (tester) async {
    await _pump(tester);
    expect(_title(tester), 'Help');
    await _press(tester, _cube(SupportSection.contact));
    expect(_title(tester), 'Write');
    expect(_cube(SupportSection.faq), findsNothing);
    await _press(tester, find.byTooltip('Back'));
    expect(_title(tester), 'Help');
    expect(_cube(SupportSection.faq), findsOneWidget);
    await _press(tester, find.byTooltip('Back'));
    expect(find.byType(SupportCenterScreen), findsNothing);
  });

  testWidgets('a tab chosen in a part or a conversation leaves Help at once',
      (tester) async {
    await _pump(tester);
    final phone = tester.element(find.text('open help', skipOffstage: false));
    MobileShellRegistry.instance.register(phone);
    addTearDown(() => MobileShellRegistry.instance.unregister(phone));
    await _press(tester, _cube(SupportSection.contact));
    final help = tester.element(find.byType(SupportCenterScreen));
    unawaited(openShellTab(help, 4));
    await _settle(tester);
    expect(find.byType(SupportCenterScreen), findsNothing);
    expect(phone.read<MainTabProvider>().index, 4);
  });

  testWidgets('on a desktop the word and stair stay and the column changes',
      (tester) async {
    await _pump(tester, size: const Size(1440, 900));
    await _press(tester, _cube(SupportSection.contact));
    expect(_title(tester), 'Help');
    expect(_cube(SupportSection.faq), findsOneWidget);
    expect(supportField('Subject'), findsOneWidget);
  });

  // V3 point 12: at every width the labels stay under their cubes.
  for (final width in <double>[900, 1100, 1280]) {
    for (final code in const ['en', 'sl']) {
      testWidgets('labels stay under their cubes at $width ($code)',
          (tester) async {
        await tester.runAsync(QaFontLoader.ensureLoaded);
        await _pump(tester,
            size: Size(width.toDouble(), 800), locale: Locale(code));
        for (final section in SupportSection.values) {
          expect(_cube(section), findsOneWidget);
          expect(find.byKey(ValueKey<String>('support-link-${section.name}')),
              findsNothing);
        }
      });
    }
  }

  testWidgets('one question is open at a time', (tester) async {
    await _pump(tester);
    final first = find.byKey(const ValueKey<String>('support_faq_0'));
    final second = find.byKey(const ValueKey<String>('support_faq_1'));
    await _press(tester, first);
    expect(find.textContaining('An open art map'), findsOneWidget);
    await _press(tester, second);
    expect(find.textContaining('An open art map'), findsNothing);
    expect(find.textContaining('Public discovery works'), findsOneWidget);
  });

  testWidgets('a draft survives leaving and stays with its account',
      (tester) async {
    final support = SupportCenterProvider(supportEnabled: true);
    final profile = signedInProfile(accountId: 'account-a');
    await _pump(tester, support: support, profile: profile);
    await _press(tester, _cube(SupportSection.contact));
    await tester.enterText(supportField('Subject'), 'Kept words');
    await _press(tester, find.byTooltip('Back'));
    await _press(tester, find.byTooltip('Back'));
    expect(find.byType(SupportCenterScreen), findsNothing);

    await _press(tester, find.text('open help'));
    await _press(tester, _cube(SupportSection.contact));
    String subject() =>
        tester.widget<TextFormField>(supportField('Subject')).controller!.text;
    expect(subject(), 'Kept words');

    profile.setCurrentUser(UserProfile(
      id: 'account-b',
      userId: 'account-b',
      walletAddress: '',
      username: 'b',
      displayName: 'B',
      bio: '',
      avatar: '',
      createdAt: DateTime(2026),
      updatedAt: DateTime(2026),
    ));
    await _settle(tester);
    expect(subject(), isEmpty);
  });

  testWidgets('details open by themselves when a draft has text in them',
      (tester) async {
    final support = SupportCenterProvider(supportEnabled: true)
      ..keepDraft(
          '',
          const SupportDraft(
              section: 'bug', fields: {'steps': 'Open the map'}));
    await _pump(tester, support: support);
    await _press(tester, _cube(SupportSection.bug));
    expect(find.text('Add details'), findsNothing);
    expect(supportField('Steps to reproduce'), findsOneWidget);
  });

  for (final code in const ['en', 'sl']) {
    testWidgets('request dates are written as the app writes dates ($code)',
        (tester) async {
      BackendApiService().setAuthTokenForTesting(
          'eyJhbGciOiJIUzI1NiIsInR5cCI6IkpXVCJ9.'
          'eyJleHAiOjQ3MzM4NTYwMDAsIndhbGxldEFkZHJlc3MiOiJXYWxsZXRUZXN0MTExMTExMTExMTExMTExMTExMTExMTExMTExMTExMTExMSJ9.'
          'signature');
      await _pump(tester, locale: Locale(code), tickets: [
        {
          'id': 't',
          'subject': 'One',
          'status': 'open',
          'kind': 'support',
          'created_at': '2026-12-08T12:00:00.000Z',
          'updated_at': '2026-12-12T12:00:00.000Z',
          'messages': [
            {
              'sender_type': 'user',
              'message': 'Words',
              'created_at': '2026-12-08T12:00:00.000Z',
            },
          ],
        },
      ]);
      String date(int day) =>
          KubusDateFormat.range(DateTime(2026, 12, day), null, locale: code)!;

      await _press(tester, _cube(SupportSection.requests));
      expect(find.textContaining(date(12)), findsOneWidget);
      expect(find.textContaining('12.12.2026'), findsNothing);
      await _press(tester, find.text('One'));
      // Opened on, and the message itself.
      expect(find.textContaining(date(8)), findsNWidgets(2));
      expect(find.textContaining('8.12.2026'), findsNothing);
    });
  }

  testWidgets('Your requests counts the replies waiting for you',
      (tester) async {
    BackendApiService().setAuthTokenForTesting(
        'eyJhbGciOiJIUzI1NiIsInR5cCI6IkpXVCJ9.'
        'eyJleHAiOjQ3MzM4NTYwMDAsIndhbGxldEFkZHJlc3MiOiJXYWxsZXRUZXN0MTExMTExMTExMTExMTExMTExMTExMTExMTExMTExMSJ9.'
        'signature');
    final support = SupportCenterProvider(supportEnabled: true);
    await _pump(tester, support: support, tickets: [
      {'id': 't', 'subject': 'One', 'status': 'pending', 'kind': 'support'},
    ]);
    // Under its cube the count has its own line (V3 point 12: no list).
    expect(find.text('Your requests\n(1)'), findsNothing);
    await _press(tester, _cube(SupportSection.requests));
    await _press(tester, find.byTooltip('Back'));
    expect(find.text('Your requests\n(1)'), findsOneWidget);
  });
}
