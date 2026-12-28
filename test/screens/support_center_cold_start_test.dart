import 'dart:convert';

import 'package:art_kubus/l10n/app_localizations.dart';
import 'package:art_kubus/providers/artwork_provider.dart';
import 'package:art_kubus/providers/pending_action_provider.dart';
import 'package:art_kubus/providers/saved_items_provider.dart';
import 'package:art_kubus/providers/support_center_provider.dart';
import 'package:art_kubus/screens/support_center_screen.dart';
import 'package:art_kubus/services/auth_credential_store.dart';
import 'package:art_kubus/services/backend_api_service.dart';
import 'package:art_kubus/services/browser_session/browser_session_api.dart';
import 'package:art_kubus/services/browser_session/browser_session_controller.dart';
import 'package:art_kubus/services/browser_session/browser_session_lock.dart';
import 'package:art_kubus/services/http_client_factory.dart';
import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Shape-only session token; the backend is faked, so only presence matters.
import '../support/support_page_fixture.dart';

const _authToken = 'eyJhbGciOiJIUzI1NiIsInR5cCI6IkpXVCJ9.'
    'eyJleHAiOjQ3MzM4NTYwMDAsIndhbGxldEFkZHJlc3MiOiJXYWxsZXRUZXN0MTExMTExMTExMTExMTExMTExMTExMTExMTExMSJ9.'
    'signature';

const _gateTitle = 'Create a free account to send a support request';

BackendApiService get api => BackendApiService();

http.Response _ok(Object? data, {int status = 200}) => http.Response(
      jsonEncode(<String, Object?>{'success': true, 'data': data}),
      status,
      headers: {'content-type': 'application/json'},
    );

Map<String, Object?> _ticket() => <String, Object?>{
      'id': 'ticket-1',
      'subject': 'Login help',
      'message': 'I cannot sign in on Android.',
      'kind': 'support',
      'status': 'open',
      'priority': 'normal',
      'created_at': '2026-10-10T09:00:00.000Z',
      'updated_at': '2026-10-10T09:00:00.000Z',
      'messages': <Map<String, Object?>>[
        <String, Object?>{
          'id': null,
          'sender_type': 'user',
          'message': 'I cannot sign in on Android.',
          'created_at': '2026-10-10T09:00:00.000Z',
        },
      ],
    };

/// The browser's own session, as a reload finds it: no bearer in the tab.
class _BrowserSession implements BrowserSessionApi {
  _BrowserSession({required this.signedIn});
  final bool signedIn;
  int restores = 0;

  @override
  Future<BrowserSessionResult> restore() async {
    restores += 1;
    return signedIn
        ? BrowserSessionResult.success(<String, dynamic>{
            'success': true,
            'data': <String, dynamic>{
              'token': _authToken,
              'user': <String, dynamic>{'id': 'acct-1'},
            },
          })
        : BrowserSessionResult.success(<String, dynamic>{'success': false});
  }

  @override
  Future<BrowserSessionResult> issue({required String loginToken}) =>
      throw UnimplementedError();

  @override
  Future<BrowserSessionResult> logout() => throw UnimplementedError();
}

/// Mounts the Support screen as a cold entry: no AppInitializer, no prior
/// session in memory. Only the stored preferences decide signed in or guest.
Widget _coldApp(SupportSection section) {
  return MultiProvider(
    providers: [
      ...islandProviders(),
      ChangeNotifierProvider<SupportCenterProvider>(
        create: (_) => SupportCenterProvider(supportEnabled: true),
      ),
      ChangeNotifierProvider<PendingActionProvider>(
        create: (_) => PendingActionProvider(),
      ),
      ChangeNotifierProvider<ArtworkProvider>(
        create: (_) => ArtworkProvider(),
      ),
      ChangeNotifierProvider<SavedItemsProvider>(
        create: (_) => SavedItemsProvider(),
      ),
    ],
    child: MaterialApp(
      locale: const Locale('en'),
      supportedLocales: AppLocalizations.supportedLocales,
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      theme: ThemeData(splashFactory: NoSplash.splashFactory),
      home: SupportCenterScreen(initialSection: section),
    ),
  );
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late List<http.Request> requests;
  late AppLocalizations l10n;

  setUp(() async {
    api.setAuthTokenForTesting(null);
    api.resetCredentialStoreForTesting();
    FlutterSecureStorage.setMockInitialValues(<String, String>{});
    requests = <http.Request>[];
    l10n = await AppLocalizations.delegate.load(const Locale('en'));
  });

  tearDown(() {
    api.setAuthTokenForTesting(null);
    api.setHttpClient(createPlatformHttpClient());
  });

  void fakeBackend(Future<http.Response> Function(http.Request) handler) {
    api.setHttpClient(MockClient((request) async {
      requests.add(request);
      return handler(request);
    }));
  }

  /// A session left by a previous run: the credential is in the platform
  /// store, and preferences carry nothing secret.
  void storeSession() {
    FlutterSecureStorage.setMockInitialValues(
        <String, String>{'jwt_token': _authToken});
    api.resetCredentialStoreForTesting();
  }

  Future<void> settle(WidgetTester tester) async {
    for (var i = 0; i < 12; i++) {
      await tester.pump(const Duration(milliseconds: 60));
    }
  }

  Finder field(String label) => supportField(label);

  bool hasAuthorization(http.Request request) =>
      request.headers.keys.any((k) => k.toLowerCase() == 'authorization');

  Iterable<http.Request> ticketListCalls() => requests.where(
        (r) => r.method == 'GET' && r.url.path == '/api/support/tickets',
      );

  Iterable<http.Request> posts() => requests.where((r) => r.method == 'POST');

  Future<void> fillContactForm(WidgetTester tester) async {
    await tester.enterText(field('Subject'), 'Login help');
    await tester.enterText(field('Message'), 'I cannot sign in on Android.');
  }

  testWidgets(
      'a cold open with a stored session loads the requests as signed in',
      (tester) async {
    tester.view.physicalSize = const Size(800, 1000);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    storeSession();
    SharedPreferences.setMockInitialValues(<String, Object>{});
    fakeBackend((_) async => _ok(<Object?>[_ticket()]));

    await tester.pumpWidget(_coldApp(SupportSection.requests));
    // The first frame is the loading state, never the guest sign-in card.
    expect(find.text(l10n.supportSignInTitle), findsNothing);

    await settle(tester);
    expect(find.text(l10n.supportSignInTitle), findsNothing);
    expect(find.text('Login help'), findsWidgets);
    expect(ticketListCalls(), hasLength(1));
    expect(hasAuthorization(ticketListCalls().single), isTrue);
  });

  for (final signedIn in <bool>[true, false]) {
    testWidgets(
        'a reload on the web asks the browser session first, '
        'signed in: $signedIn', (tester) async {
      tester.view.physicalSize = const Size(800, 1000);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);
      SharedPreferences.setMockInitialValues(<String, Object>{});
      api.resetCredentialStoreForTesting(store: AuthCredentialStore(web: true));
      final session = _BrowserSession(signedIn: signedIn);
      api.debugSetBrowserSessionForTesting(
        BrowserSessionController(
            api: session, lock: InProcessBrowserSessionLock()),
        isWeb: () => true,
      );
      addTearDown(() => api.debugSetBrowserSessionForTesting(null));
      fakeBackend((_) async => _ok(<Object?>[_ticket()]));

      await tester.pumpWidget(_coldApp(SupportSection.requests));
      await settle(tester);

      expect(session.restores, 1);
      expect(find.text(l10n.supportSignInTitle),
          signedIn ? findsNothing : findsOneWidget);
      expect(find.text('Login help'), signedIn ? findsWidgets : findsNothing);
      expect(ticketListCalls(), hasLength(signedIn ? 1 : 0));
    });
  }

  testWidgets('a cold open with no stored session stays a guest',
      (tester) async {
    tester.view.physicalSize = const Size(800, 1000);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    SharedPreferences.setMockInitialValues(<String, Object>{});
    fakeBackend((_) async => _ok(<Object?>[]));

    await tester.pumpWidget(_coldApp(SupportSection.requests));
    await settle(tester);

    expect(find.text(l10n.supportSignInTitle), findsOneWidget);
    expect(ticketListCalls(), isEmpty);
  });

  testWidgets(
      'a cold Send with a stored session goes out without the guest gate',
      (tester) async {
    tester.view.physicalSize = const Size(800, 1000);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    storeSession();
    SharedPreferences.setMockInitialValues(<String, Object>{});
    fakeBackend((request) async {
      if (request.method == 'POST') return _ok(_ticket(), status: 201);
      return _ok(<Object?>[]);
    });

    await tester.pumpWidget(_coldApp(SupportSection.contact));
    await settle(tester);
    await fillContactForm(tester);
    await tester.ensureVisible(find.text('Send request'));
    await tester.pump();
    await tester.tap(find.text('Send request'));
    await settle(tester);
    await settle(tester);

    expect(find.text(_gateTitle), findsNothing);
    expect(posts(), hasLength(1));
    expect(hasAuthorization(posts().single), isTrue);
  });

  testWidgets(
      'a Send tapped before the stored session has loaded is still sent as signed in',
      (tester) async {
    tester.view.physicalSize = const Size(800, 1000);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    storeSession();
    SharedPreferences.setMockInitialValues(<String, Object>{});
    fakeBackend((request) async {
      if (request.method == 'POST') return _ok(_ticket(), status: 201);
      return _ok(<Object?>[]);
    });

    await tester.pumpWidget(_coldApp(SupportSection.contact));
    await tester.pump();
    await fillContactForm(tester);
    await tester.ensureVisible(find.text('Send request'));
    await tester.pump();
    await tester.tap(find.text('Send request'));
    await settle(tester);
    await settle(tester);

    expect(find.text(_gateTitle), findsNothing);
    expect(posts(), hasLength(1));
  });

  testWidgets(
      'a cold Send with no stored session meets the guest gate and sends nothing',
      (tester) async {
    tester.view.physicalSize = const Size(800, 1000);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    SharedPreferences.setMockInitialValues(<String, Object>{});
    fakeBackend((_) async => _ok(<Object?>[]));

    await tester.pumpWidget(_coldApp(SupportSection.contact));
    await settle(tester);
    await fillContactForm(tester);
    await tester.ensureVisible(find.text('Send request'));
    await tester.pump();
    await tester.tap(find.text('Send request'));
    await settle(tester);

    expect(find.text(_gateTitle), findsOneWidget);
    expect(posts(), isEmpty);
  });
}
