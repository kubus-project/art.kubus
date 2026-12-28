import 'package:flutter/services.dart';
import 'package:art_kubus/l10n/app_localizations.dart';
import 'package:art_kubus/providers/locale_provider.dart';
import 'package:art_kubus/providers/notification_provider.dart';
import 'package:art_kubus/providers/profile_provider.dart';
import 'package:art_kubus/providers/security_gate_provider.dart';
import 'package:art_kubus/providers/themeprovider.dart';
import 'package:art_kubus/providers/wallet_provider.dart';
import 'package:art_kubus/widgets/security_gate_overlay.dart';
import 'package:art_kubus/widgets/glass_components.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _Wallet extends WalletProvider {
  _Wallet({required this.pinStoreThrows}) : super(deferInit: true);

  final bool pinStoreThrows;

  /// Mirrors the swallowing variant: an unreadable store reads as "no PIN".
  @override
  Future<bool> hasPin() async => false;

  @override
  Future<bool> hasPinOrThrow() async {
    if (pinStoreThrows) throw StateError('secure storage unavailable');
    return true;
  }

  @override
  Future<bool> canUseBiometrics() async => false;
}

Future<void> _pumpLockedOverlay(
  WidgetTester tester, {
  required _Wallet wallet,
  Locale locale = const Locale('en'),
}) async {
  final gate = SecurityGateProvider(promptCooldown: Duration.zero);
  gate.bindDependencies(
    profileProvider: ProfileProvider(),
    walletProvider: wallet,
    notificationProvider: NotificationProvider(),
  );
  await gate.lock(SecurityLockReason.sensitiveAction);
  expect(gate.isLocked, isTrue);

  await tester.pumpWidget(
    MultiProvider(
      providers: [
        ChangeNotifierProvider<ThemeProvider>(create: (_) => ThemeProvider()),
        ChangeNotifierProvider<LocaleProvider>(create: (_) => LocaleProvider()),
        ChangeNotifierProvider<WalletProvider>.value(value: wallet),
        ChangeNotifierProvider<SecurityGateProvider>.value(value: gate),
      ],
      child: MaterialApp(
        locale: locale,
        supportedLocales: AppLocalizations.supportedLocales,
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        home: const SecurityGateOverlay(child: SizedBox.shrink()),
      ),
    ),
  );
  await tester.pump();
  await tester.pump();
}

/// The overlay reads the PIN lockout from secure storage as soon as it opens.
/// Without a platform answer that read stays in flight, and the bounded
/// queue timeout in PinAuthService is still armed when the test ends. An empty
/// store answers immediately, so no timer outlives the test.
const MethodChannel _secureStorage =
    MethodChannel('plugins.it_nomads.com/flutter_secure_storage');

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(_secureStorage, (call) async => null);
  });

  tearDown(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(_secureStorage, null);
  });

  testWidgets('an unreadable PIN store still offers the PIN field',
      (tester) async {
    await _pumpLockedOverlay(
      tester,
      wallet: _Wallet(pinStoreThrows: true),
    );

    expect(find.byType(TextField), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('a readable store with a PIN shows the PIN field',
      (tester) async {
    await _pumpLockedOverlay(
      tester,
      wallet: _Wallet(pinStoreThrows: false),
    );

    expect(find.byType(TextField), findsOneWidget);
  });

  testWidgets('the English lock description also fits the PIN path',
      (tester) async {
    await _pumpLockedOverlay(
      tester,
      wallet: _Wallet(pinStoreThrows: false),
    );

    expect(find.text('App locked'), findsOneWidget);
    expect(find.text("Confirm it's you to continue."), findsOneWidget);
    expect(find.byType(TextField), findsOneWidget);
  });

  testWidgets('the Slovenian lock description also fits the PIN path',
      (tester) async {
    await _pumpLockedOverlay(
      tester,
      wallet: _Wallet(pinStoreThrows: false),
      locale: const Locale('sl'),
    );

    expect(find.text('Aplikacija je zaklenjena'), findsOneWidget);
    expect(find.text('Za nadaljevanje potrdi, da si to ti.'), findsOneWidget);
    expect(find.byType(TextField), findsOneWidget);
  });

  testWidgets('locked cover is opaque, blocks the page and owns focus',
      (tester) async {
    for (final size in <Size>[const Size(390, 844), const Size(1440, 900)]) {
      await tester.binding.setSurfaceSize(size);
      var backgroundPressed = 0;
      final gate = SecurityGateProvider(promptCooldown: Duration.zero);
      final wallet = _Wallet(pinStoreThrows: false);
      gate.bindDependencies(
        profileProvider: ProfileProvider(),
        walletProvider: wallet,
        notificationProvider: NotificationProvider(),
      );
      await gate.lock(SecurityLockReason.sensitiveAction);

      await tester.pumpWidget(
        MultiProvider(
          providers: [
            ChangeNotifierProvider<ThemeProvider>(
                create: (_) => ThemeProvider()),
            ChangeNotifierProvider<LocaleProvider>(
                create: (_) => LocaleProvider()),
            ChangeNotifierProvider<WalletProvider>.value(value: wallet),
            ChangeNotifierProvider<SecurityGateProvider>.value(value: gate),
          ],
          child: MaterialApp(
            locale: const Locale('en'),
            supportedLocales: AppLocalizations.supportedLocales,
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            home: SecurityGateOverlay(
              child: Scaffold(
                body: Center(
                  child: TextButton(
                    onPressed: () => backgroundPressed += 1,
                    child: const Text('behind lock'),
                  ),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pump();
      await tester.pump();

      final cover = find.byKey(const Key('security_lock_ground'));
      expect(cover, findsOneWidget);
      expect(tester.getSize(cover), size);
      expect(
          find.byKey(const Key('security_lock_focus_scope')), findsOneWidget);
      expect(
        (tester
                .widget<FocusScope>(
                  find.byKey(const Key('security_lock_focus_scope')),
                )
                .focusNode! as FocusScopeNode)
            .traversalEdgeBehavior,
        TraversalEdgeBehavior.closedLoop,
      );
      expect(find.byType(LiquidGlassPanel), findsNothing);
      expect(find.text('behind lock'), findsOneWidget);

      await tester.tap(find.text('behind lock'), warnIfMissed: false);
      await tester.pump();
      expect(backgroundPressed, 0);
      expect(tester.takeException(), isNull);
    }
    addTearDown(() => tester.binding.setSurfaceSize(null));
  });
}
