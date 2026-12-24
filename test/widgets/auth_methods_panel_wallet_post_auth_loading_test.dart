import 'dart:convert';

import 'package:art_kubus/widgets/common/kubus_icon.dart';
import 'package:art_kubus/l10n/app_localizations.dart';
import 'package:art_kubus/providers/cache_provider.dart';
import 'package:art_kubus/providers/chat_provider.dart';
import 'package:art_kubus/providers/profile_provider.dart';
import 'package:art_kubus/providers/saved_items_provider.dart';
import 'package:art_kubus/providers/security_gate_provider.dart';
import 'package:art_kubus/providers/wallet_provider.dart';
import 'package:art_kubus/services/auth_redirect_controller.dart';
import 'package:art_kubus/services/backend_api_service.dart';
import 'package:art_kubus/widgets/auth/post_auth_loading_screen.dart';
import 'package:art_kubus/widgets/auth_methods_panel.dart';
import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

Widget _buildApp({
  required Widget child,
  required WalletProvider walletProvider,
}) {
  return MultiProvider(
    providers: [
      ChangeNotifierProvider<WalletProvider>.value(value: walletProvider),
      ChangeNotifierProvider<CacheProvider>(create: (_) => CacheProvider()),
      ChangeNotifierProvider<ChatProvider>(create: (_) => ChatProvider()),
      ChangeNotifierProvider<ProfileProvider>(create: (_) => ProfileProvider()),
      ChangeNotifierProvider<SavedItemsProvider>(
        create: (_) => SavedItemsProvider(),
      ),
      ChangeNotifierProvider<SecurityGateProvider>(
        create: (_) => SecurityGateProvider(),
      ),
    ],
    child: MaterialApp(
      locale: const Locale('en'),
      supportedLocales: AppLocalizations.supportedLocales,
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      home: child,
    ),
  );
}

String _buildJwtWithWallet(String walletAddress) {
  final payload = base64Url
      .encode(
        utf8.encode(
          jsonEncode(<String, Object>{
            'walletAddress': walletAddress,
            'sub': 'test',
          }),
        ),
      )
      .replaceAll('=', '');
  return 'e30.$payload.';
}

Future<void> _handleWalletResult(
  WidgetTester tester,
  Object? routeResult, {
  String? fallbackWalletAddress,
}) async {
  final state = tester.state(find.byType(AuthMethodsPanel)) as dynamic;
  await state.debugHandleWalletFlowResult(
    routeResult,
    fallbackWalletAddress: fallbackWalletAddress,
  );
}

Future<void> _triggerAuthSuccess(
  WidgetTester tester,
  Map<String, dynamic> payload, {
  required AuthOrigin origin,
}) async {
  final state = tester.state(find.byType(AuthMethodsPanel)) as dynamic;
  await state.debugTriggerAuthSuccess(payload, origin: origin);
}

Future<void> _drainPostAuthTimers(WidgetTester tester) async {
  await tester.pump(const Duration(seconds: 13));
  await tester.pump();
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    // Accepting a wallet token stores the session in the platform store.
    FlutterSecureStorage.setMockInitialValues(<String, String>{});
    BackendApiService().resetCredentialStoreForTesting();
    SharedPreferences.setMockInitialValues(<String, Object>{});
    final api = BackendApiService();
    api.setAuthTokenForTesting(null);
    api.setHttpClient(MockClient((_) async => http.Response('Not found', 404)));
  });

  tearDown(() {
    final api = BackendApiService();
    api.setAuthTokenForTesting(null);
  });

  testWidgets(
      'debugTriggerAuthSuccess with wallet hides methods and shows loading',
      (tester) async {
    final walletProvider = WalletProvider(deferInit: true);

    await tester.pumpWidget(
      _buildApp(
        child: const Scaffold(body: AuthMethodsPanel(embedded: true)),
        walletProvider: walletProvider,
      ),
    );

    expect(find.byType(PostAuthLoadingScreen), findsNothing);

    await _triggerAuthSuccess(
      tester,
      const <String, dynamic>{
        'data': <String, dynamic>{
          'user': <String, dynamic>{
            'id': 'u1',
            'walletAddress': 'wallet-xyz',
          },
        },
      },
      origin: AuthOrigin.wallet,
    );
    await tester.pump();

    expect(find.byType(PostAuthLoadingScreen), findsOneWidget);
    expect(
        find.byWidgetPredicate(
            (w) => w is KubusIcon && w.glyph == KubusGlyph.wallet),
        findsNothing);
    final loading = tester
        .widget<PostAuthLoadingScreen>(find.byType(PostAuthLoadingScreen));
    expect(loading.origin, AuthOrigin.wallet);
    expect(loading.walletAddress, 'wallet-xyz');

    await _drainPostAuthTimers(tester);
  });

  testWidgets('wallet result with backend token shows loading inline',
      (tester) async {
    final walletProvider = WalletProvider(deferInit: true);

    await tester.pumpWidget(
      _buildApp(
        child: const Scaffold(body: AuthMethodsPanel(embedded: true)),
        walletProvider: walletProvider,
      ),
    );

    await tester.runAsync(() async {
      final state = tester.state(find.byType(AuthMethodsPanel)) as dynamic;
      await state.debugHandleWalletFlowResult(
        <String, dynamic>{
          'success': true,
          'token': _buildJwtWithWallet('wallet-from-result'),
          'data': <String, dynamic>{'walletAddress': 'wallet-from-result'},
        },
      );
    });
    await tester.pump();

    expect(find.byType(PostAuthLoadingScreen), findsOneWidget);
    final loading = tester
        .widget<PostAuthLoadingScreen>(find.byType(PostAuthLoadingScreen));
    expect(loading.walletAddress, 'wallet-from-result');

    await _drainPostAuthTimers(tester);
  });

  testWidgets('wallet-only result without token leaves auth methods visible',
      (tester) async {
    final walletProvider = WalletProvider(deferInit: true);

    await tester.pumpWidget(
      _buildApp(
        child: const Scaffold(body: AuthMethodsPanel(embedded: true)),
        walletProvider: walletProvider,
      ),
    );

    await _handleWalletResult(
      tester,
      const <String, dynamic>{
        'success': true,
        'data': <String, dynamic>{'walletAddress': 'wallet-from-result'},
      },
    );
    await tester.pump();

    final l10n = AppLocalizations.of(
      tester.element(find.byType(AuthMethodsPanel)),
    )!;
    expect(find.byType(PostAuthLoadingScreen), findsNothing);
    expect(find.byType(AuthMethodsPanel), findsOneWidget);
    expect(find.text(l10n.authWalletSignInFailed), findsOneWidget);
  });

  testWidgets('wallet cancel leaves auth methods visible', (tester) async {
    final walletProvider = WalletProvider(deferInit: true);

    await tester.pumpWidget(
      _buildApp(
        child: const Scaffold(body: AuthMethodsPanel(embedded: true)),
        walletProvider: walletProvider,
      ),
    );

    await _handleWalletResult(tester, null);
    await tester.pump();

    expect(find.byType(PostAuthLoadingScreen), findsNothing);
    expect(find.byType(AuthMethodsPanel), findsOneWidget);
  });

  testWidgets('malformed wallet result leaves auth methods visible',
      (tester) async {
    final walletProvider = WalletProvider(deferInit: true);

    await tester.pumpWidget(
      _buildApp(
        child: const Scaffold(body: AuthMethodsPanel(embedded: true)),
        walletProvider: walletProvider,
      ),
    );

    await _handleWalletResult(
      tester,
      const <String, dynamic>{'data': <String, dynamic>{}},
    );
    await tester.pump();

    final l10n = AppLocalizations.of(
      tester.element(find.byType(AuthMethodsPanel)),
    )!;
    expect(find.byType(PostAuthLoadingScreen), findsNothing);
    expect(find.byType(AuthMethodsPanel), findsOneWidget);
    expect(find.text(l10n.authWalletSignInFailed), findsOneWidget);
  });

  testWidgets(
      'explicit wallet failure leaves methods visible and reports error',
      (tester) async {
    Object? reportedError;
    final walletProvider = WalletProvider(deferInit: true);

    await tester.pumpWidget(
      _buildApp(
        child: Scaffold(
          body: AuthMethodsPanel(
            embedded: true,
            onError: (error) {
              reportedError = error;
            },
          ),
        ),
        walletProvider: walletProvider,
      ),
    );

    await _handleWalletResult(
      tester,
      const <String, dynamic>{
        'success': false,
        'error': 'bad',
      },
    );
    await tester.pump();

    final l10n = AppLocalizations.of(
      tester.element(find.byType(AuthMethodsPanel)),
    )!;
    expect(find.byType(PostAuthLoadingScreen), findsNothing);
    expect(find.byType(AuthMethodsPanel), findsOneWidget);
    expect(find.text(l10n.authWalletSignInFailed), findsOneWidget);
    expect(reportedError, 'bad');
  });

  testWidgets(
      'null wallet result with fresh token enters loading after /me verifies',
      (tester) async {
    final api = BackendApiService();
    api.setAuthTokenForTesting(_buildJwtWithWallet('wallet-from-token'));
    api.setHttpClient(
      MockClient((request) async {
        if (request.url.path == '/api/profiles/me') {
          return http.Response(
            jsonEncode(<String, Object?>{
              'success': true,
              'data': <String, Object?>{
                'userId': 'user-1',
                'walletAddress': 'wallet-from-token',
              },
            }),
            200,
            headers: const <String, String>{
              'content-type': 'application/json',
            },
          );
        }
        return http.Response('Not found', 404);
      }),
    );

    final walletProvider = WalletProvider(deferInit: true);

    await tester.pumpWidget(
      _buildApp(
        child: const Scaffold(body: AuthMethodsPanel(embedded: true)),
        walletProvider: walletProvider,
      ),
    );

    await tester.runAsync(() async {
      final state = tester.state(find.byType(AuthMethodsPanel)) as dynamic;
      await state.debugHandleWalletFlowResult(null);
    });
    await tester.pump();

    expect(find.byType(PostAuthLoadingScreen), findsOneWidget);
    final loading = tester
        .widget<PostAuthLoadingScreen>(find.byType(PostAuthLoadingScreen));
    expect(loading.walletAddress, 'wallet-from-token');

    await _drainPostAuthTimers(tester);
  });

  testWidgets('onAuthSuccess is not called before coordinator completes',
      (tester) async {
    var callbackCount = 0;
    final walletProvider = WalletProvider(deferInit: true);

    await tester.pumpWidget(
      _buildApp(
        child: Scaffold(
          body: AuthMethodsPanel(
            embedded: true,
            onAuthSuccess: (_) async {
              callbackCount++;
            },
          ),
        ),
        walletProvider: walletProvider,
      ),
    );

    await tester.runAsync(() async {
      final state = tester.state(find.byType(AuthMethodsPanel)) as dynamic;
      await state.debugHandleWalletFlowResult(
        <String, dynamic>{
          'token': _buildJwtWithWallet('wallet-before-complete'),
          'walletAddress': 'wallet-before-complete',
        },
      );
    });
    await tester.pump();

    expect(find.byType(PostAuthLoadingScreen), findsOneWidget);
    expect(callbackCount, 0);

    await _drainPostAuthTimers(tester);
  });
}
