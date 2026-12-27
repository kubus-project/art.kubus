import 'dart:collection';

import 'package:art_kubus/l10n/app_localizations.dart';
import 'package:art_kubus/providers/security_gate_provider.dart';
import 'package:art_kubus/providers/themeprovider.dart';
import 'package:art_kubus/providers/wallet_provider.dart';
import 'package:art_kubus/screens/web3/wallet/mnemonic_reveal_screen.dart';
import 'package:art_kubus/utils/kubus_family_tokens.dart';
import 'package:art_kubus/widgets/glass_components.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _QueuedSecurityGateProvider extends SecurityGateProvider {
  _QueuedSecurityGateProvider(List<bool> results)
      : _results = Queue<bool>.from(results);

  final Queue<bool> _results;

  @override
  Future<bool> requireSensitiveActionVerification() async {
    if (_results.isEmpty) return true;
    return _results.removeFirst();
  }
}

class _FakeWalletProvider extends WalletProvider {
  _FakeWalletProvider({required this.mnemonic}) : super(deferInit: true);

  final String mnemonic;
  bool markedBackedUp = false;

  @override
  Future<String?> readCachedMnemonic() async => mnemonic;

  @override
  Future<void> markMnemonicBackedUp({
    String? walletAddress,
    bool Function()? sessionStillValid,
  }) async {
    markedBackedUp = true;
  }
}

Widget _buildApp({
  required SecurityGateProvider gate,
  required WalletProvider wallet,
}) {
  return MultiProvider(
    providers: [
      ChangeNotifierProvider<ThemeProvider>(
        create: (_) => ThemeProvider(),
      ),
      ChangeNotifierProvider<SecurityGateProvider>.value(value: gate),
      ChangeNotifierProvider<WalletProvider>.value(value: wallet),
    ],
    child: const MaterialApp(
      locale: Locale('en'),
      supportedLocales: AppLocalizations.supportedLocales,
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      home: MnemonicRevealScreen(),
    ),
  );
}

Widget _buildEmbeddedApp({
  required SecurityGateProvider gate,
  required WalletProvider wallet,
  required double width,
}) {
  return MultiProvider(
    providers: [
      ChangeNotifierProvider<ThemeProvider>(
        create: (_) => ThemeProvider(),
      ),
      ChangeNotifierProvider<SecurityGateProvider>.value(value: gate),
      ChangeNotifierProvider<WalletProvider>.value(value: wallet),
    ],
    child: MaterialApp(
      locale: const Locale('en'),
      supportedLocales: AppLocalizations.supportedLocales,
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      home: Scaffold(
        body: Center(
          child: SizedBox(
            width: width,
            child: SingleChildScrollView(
              child: MnemonicRevealContent(
                embedded: true,
                onCompleted: () {},
                onClose: () {},
              ),
            ),
          ),
        ),
      ),
    ),
  );
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  const mnemonic = 'alpha beta gamma delta epsilon zeta eta theta';

  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
  });

  testWidgets(
      'allows reveal and copy when sensitive verification does not block access',
      (tester) async {
    String? clipboardText;
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      SystemChannels.platform,
      (call) async {
        if (call.method == 'Clipboard.setData') {
          clipboardText =
              (call.arguments as Map<Object?, Object?>)['text'] as String?;
        }
        return null;
      },
    );
    const protected = MethodChannel('art.kubus/clipboard');
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      protected,
      (call) async {
        if (call.method == 'copySensitive') {
          clipboardText = call.arguments as String?;
        }
        return null;
      },
    );
    addTearDown(() {
      tester.binding.defaultBinaryMessenger
        ..setMockMethodCallHandler(SystemChannels.platform, null)
        ..setMockMethodCallHandler(protected, null);
    });

    final gate = _QueuedSecurityGateProvider(<bool>[true, true]);
    final wallet = _FakeWalletProvider(mnemonic: mnemonic);

    await tester.pumpWidget(_buildApp(gate: gate, wallet: wallet));
    await tester.pumpAndSettle();

    expect(find.byType(LiquidGlassCard), findsNothing);
    expect(find.byType(FrostedContainer), findsNothing);
    expect(find.text('alpha'), findsNothing);

    await tester.tap(find.text('Show'));
    await tester.pumpAndSettle();

    expect(find.text('alpha'), findsOneWidget);

    await tester.tap(find.text('Copy'));
    await tester.pumpAndSettle();

    expect(clipboardText, mnemonic);
    expect(find.text('Mnemonic copied to clipboard'), findsOneWidget);
    // The copy leaves the clipboard after a minute.
    await tester.pump(const Duration(seconds: 61));
  });

  testWidgets('keeps the mnemonic masked when verification fails',
      (tester) async {
    final gate = _QueuedSecurityGateProvider(<bool>[true, false]);
    final wallet = _FakeWalletProvider(mnemonic: mnemonic);

    await tester.pumpWidget(_buildApp(gate: gate, wallet: wallet));
    await tester.pumpAndSettle();

    expect(find.text('alpha'), findsNothing);

    await tester.tap(find.text('Show'));
    await tester.pumpAndSettle();

    expect(find.text('alpha'), findsNothing);
    expect(find.text('Authentication failed'), findsOneWidget);
  });

  for (final width in <double>[600, 320]) {
    testWidgets(
        'embedded mnemonic grid lays out without clipping at width $width',
        (tester) async {
      await tester.binding.setSurfaceSize(const Size(900, 1400));
      addTearDown(() async => tester.binding.setSurfaceSize(null));

      final gate = _QueuedSecurityGateProvider(<bool>[true, true]);
      final wallet = _FakeWalletProvider(mnemonic: mnemonic);

      await tester.pumpWidget(
        _buildEmbeddedApp(gate: gate, wallet: wallet, width: width),
      );
      await tester.pumpAndSettle();

      // Masked state must render without overflow exceptions.
      expect(tester.takeException(), isNull);

      await tester.tap(find.text('Show'));
      await tester.pumpAndSettle();

      // Revealed words render, with no layout overflow at either width.
      expect(tester.takeException(), isNull);
      expect(find.text('alpha'), findsOneWidget);
      expect(find.text('theta'), findsOneWidget);

      // Revealed words must never be truncated with an ellipsis.
      final wordText = tester.widget<Text>(find.text('alpha'));
      expect(wordText.overflow, isNot(TextOverflow.ellipsis));
    });
  }

  testWidgets('word grid uses two phone columns and three desktop columns',
      (tester) async {
    for (final width in <double>[390, 1440]) {
      await tester.binding.setSurfaceSize(Size(width, 1100));
      final gate = _QueuedSecurityGateProvider(<bool>[true]);
      final wallet = _FakeWalletProvider(mnemonic: mnemonic);
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pumpWidget(
        _buildEmbeddedApp(gate: gate, wallet: wallet, width: width),
      );
      await tester.pumpAndSettle();

      expect(find.text('alpha'), findsNothing);
      expect(find.byType(LiquidGlassCard), findsNothing);
      expect(find.byType(FrostedContainer), findsNothing);
      await tester.tap(find.text('Show'));
      await tester.pumpAndSettle();

      final alpha = tester.getTopLeft(find.text('alpha'));
      final beta = tester.getTopLeft(find.text('beta'));
      final gamma = tester.getTopLeft(find.text('gamma'));
      expect(alpha.dy, beta.dy);
      if (width >= KubusGrid.desktopFrom) {
        expect(alpha.dy, gamma.dy);
      } else {
        expect(gamma.dy, greaterThan(alpha.dy));
      }
      final word = tester.widget<Text>(find.text('alpha'));
      expect(
        word.style?.fontSize,
        KubusFamilyType.of(tester.element(find.text('alpha'))).control.fontSize,
      );
      expect(tester.takeException(), isNull);
    }
    addTearDown(() => tester.binding.setSurfaceSize(null));
  });
}
