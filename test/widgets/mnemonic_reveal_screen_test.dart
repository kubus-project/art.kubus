import 'dart:async';
import 'dart:collection';

import 'package:art_kubus/l10n/app_localizations.dart';
import 'package:art_kubus/providers/security_gate_provider.dart';
import 'package:art_kubus/providers/themeprovider.dart';
import 'package:art_kubus/providers/wallet_provider.dart';
import 'package:art_kubus/services/account_identity.dart';
import 'package:art_kubus/screens/web3/wallet/mnemonic_reveal_screen.dart';
import 'package:art_kubus/utils/kubus_family_tokens.dart';
import 'package:art_kubus/utils/wallet_utils.dart';
import 'package:art_kubus/widgets/common/kubus_square_title.dart';
import 'package:art_kubus/widgets/glass_components.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

const _knownWalletAddress = 'KnownWallet2222222222222222222222222';

class _QueuedSecurityGateProvider extends SecurityGateProvider {
  _QueuedSecurityGateProvider(List<bool> results)
      : _results = Queue<bool>.from(results);

  final Queue<bool> _results;
  int checks = 0;

  @override
  Future<bool> requireSensitiveActionVerification() async {
    checks++;
    if (_results.isEmpty) return true;
    return _results.removeFirst();
  }
}

class _FakeWalletProvider extends WalletProvider {
  _FakeWalletProvider({required this.mnemonic, this.stored})
      : super(deferInit: true);

  final String mnemonic;

  /// Answers in place of the store, one after another.
  final List<StoredRecoveryPhrase?>? stored;
  bool markedBackedUp = false;
  String? markedWallet;
  bool markResult = true;

  @override
  Future<StoredRecoveryPhrase?> readStoredRecoveryPhrase() async =>
      stored == null
          ? StoredRecoveryPhrase(
              phrase: mnemonic,
              walletAddress: _knownWalletAddress,
            )
          : stored!.removeAt(0);

  @override
  Future<String?> readCachedMnemonic() async => mnemonic;

  @override
  Future<bool> markMnemonicBackedUp({
    String? walletAddress,
    bool Function()? sessionStillValid,
  }) async {
    markedBackedUp = true;
    markedWallet = walletAddress;
    return markResult;
  }
}

class _DeferredWalletProvider extends _FakeWalletProvider {
  _DeferredWalletProvider({required super.mnemonic});

  final Completer<StoredRecoveryPhrase?> answer =
      Completer<StoredRecoveryPhrase?>();
  int reads = 0;

  @override
  Future<StoredRecoveryPhrase?> readStoredRecoveryPhrase() {
    reads++;
    return answer.future;
  }
}

Widget _buildApp({
  required SecurityGateProvider gate,
  required WalletProvider wallet,
  Locale locale = const Locale('en'),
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
      locale: locale,
      supportedLocales: AppLocalizations.supportedLocales,
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      home: MnemonicRevealScreen(),
    ),
  );
}

void _expectRevealTitle(WidgetTester tester, AppLocalizations l10n) {
  final title = find.byType(KubusSquareTitle);
  expect(title, findsOneWidget);
  expect(tester.widget<KubusSquareTitle>(title).title,
      l10n.mnemonicRevealPageTitle);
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
    AccountIdentity.resetForTesting();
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

  testWidgets('drops a phrase read that answers after the account changes',
      (tester) async {
    AccountIdentity.setAccountKey('account-a');
    final wallet = _DeferredWalletProvider(mnemonic: mnemonic);
    await tester.pumpWidget(
      _buildApp(
          gate: _QueuedSecurityGateProvider(<bool>[true]), wallet: wallet),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 600));

    expect(wallet.reads, 1);
    AccountIdentity.setAccountKey('account-b');
    await AccountIdentity.notifyChanged();
    await tester.pump();
    wallet.answer.complete(const StoredRecoveryPhrase(
      phrase: mnemonic,
      walletAddress: _knownWalletAddress,
    ));
    await tester.pump();

    expect(find.text('alpha'), findsNothing);
    expect(find.text('Copy'), findsNothing);
    expect(find.text('Show'), findsNothing);
  });

  testWidgets('a revealed phrase is cleared when its account changes',
      (tester) async {
    AccountIdentity.setAccountKey('account-a');
    final wallet = _FakeWalletProvider(mnemonic: mnemonic);
    await tester.pumpWidget(
      _buildApp(
        gate: _QueuedSecurityGateProvider(<bool>[true, true]),
        wallet: wallet,
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 600));

    await tester.tap(find.text('Show'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 600));
    expect(find.text('alpha'), findsOneWidget);

    AccountIdentity.setAccountKey('account-b');
    await AccountIdentity.notifyChanged();
    await tester.pump();

    expect(find.text('alpha'), findsNothing);
    expect(find.text('Copy'), findsNothing);
    expect(find.text('Show'), findsNothing);
    expect(wallet.markedBackedUp, isFalse);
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

  for (final locale in const <Locale>[Locale('en'), Locale('sl')]) {
    testWidgets(
        "another account's phrase stays named in ${locale.languageCode}",
        (tester) async {
      // Tall enough that the title stays built above the longest notice.
      await tester.binding.setSurfaceSize(const Size(800, 1600));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      const other = 'OtherWallet1111111111111111111111';
      final wallet = _FakeWalletProvider(mnemonic: mnemonic, stored: [
        const StoredRecoveryPhrase(
          phrase: mnemonic,
          walletAddress: other,
          ofAnotherAccount: true,
        ),
      ])
        ..setCurrentWalletAddressForTesting(
            'OwnWallet222222222222222222222222');
      await tester.pumpWidget(_buildApp(
        gate: _QueuedSecurityGateProvider([]),
        wallet: wallet,
        locale: locale,
      ));
      await tester.pumpAndSettle();
      final l10n = AppLocalizations.of(
          tester.element(find.byType(MnemonicRevealScreen)))!;
      final short = WalletUtils.shortAddress(other);

      expect(
        l10n.mnemonicRevealPageTitle,
        locale.languageCode == 'sl' ? 'Fraza' : 'Phrase',
      );
      _expectRevealTitle(tester, l10n);
      expect(
          find.text(l10n.walletRecoveryPhraseOtherWalletTitle), findsOneWidget);
      expect(find.text(l10n.walletRecoveryPhraseOtherWalletNotice(short)),
          findsOneWidget);
      expect(find.text(l10n.mnemonicRevealShowButton), findsNothing);
      expect(find.text(l10n.commonCopy), findsNothing);

      // Asked for by name, it stays named, and only that wallet is marked.
      Future<void> press(String label) async {
        await tester.ensureVisible(find.text(label));
        await tester.pumpAndSettle();
        await tester.tap(find.text(label));
        await tester.pumpAndSettle();
      }

      await press(l10n.commonContinue);
      _expectRevealTitle(tester, l10n);
      expect(
          find.text(l10n.walletRecoveryPhraseOtherWalletTitle), findsOneWidget);
      expect(find.text(l10n.walletRecoveryPhraseOtherWalletNotice(short)),
          findsOneWidget);
      expect(find.text(l10n.mnemonicRevealPrivacyWarning), findsNothing);
      await press(l10n.mnemonicRevealShowButton);
      _expectRevealTitle(tester, l10n);
      expect(find.text(l10n.walletRecoveryPhraseOtherWalletNotice(short)),
          findsOneWidget);
      expect(find.text('alpha'), findsOneWidget);
      // Hidden again, they can still be confirmed.
      await press(l10n.mnemonicRevealHideButton);
      expect(find.text('alpha'), findsNothing);
      expect(find.text(l10n.mnemonicRevealShowButton), findsOneWidget);
      await press(l10n.walletBackupConfirmAction);
      expect(wallet.markedWallet, other);
    });
  }

  testWidgets('with large letters a word of the phrase is never broken',
      (tester) async {
    addTearDown(() => tester.binding.setSurfaceSize(null));
    addTearDown(tester.platformDispatcher.clearAllTestValues);
    for (final (width, scale) in const [(360.0, 1.0), (360.0, 2.0)]) {
      await tester.binding.setSurfaceSize(Size(width, 2400));
      tester.platformDispatcher.textScaleFactorTestValue = scale;
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pumpWidget(_buildEmbeddedApp(
        gate: _QueuedSecurityGateProvider(<bool>[true]),
        wallet: _FakeWalletProvider(mnemonic: mnemonic),
        width: width,
      ));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Show'));
      await tester.pumpAndSettle();
      for (final word in mnemonic.split(' ')) {
        final paragraph = tester.renderObject<RenderParagraph>(find
            .descendant(of: find.text(word), matching: find.byType(RichText))
            .first);
        expect(
          paragraph.getMinIntrinsicWidth(double.infinity),
          lessThanOrEqualTo(paragraph.constraints.maxWidth),
          reason: '$word at $width, $scale',
        );
      }
      expect(tester.takeException(), isNull);
    }
  });

  for (final locale in const <Locale>[Locale('en'), Locale('sl')]) {
    testWidgets('unknown wallet page copy is neutral in ${locale.languageCode}',
        (tester) async {
      // Tall enough that the title stays built above the button.
      await tester.binding.setSurfaceSize(const Size(800, 1600));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      final wallet = _FakeWalletProvider(mnemonic: mnemonic, stored: [
        const StoredRecoveryPhrase(phrase: mnemonic, walletAddress: ''),
      ]);
      await tester.pumpWidget(_buildApp(
        gate: _QueuedSecurityGateProvider([]),
        wallet: wallet,
        locale: locale,
      ));
      await tester.pumpAndSettle();
      final l10n = AppLocalizations.of(
        tester.element(find.byType(MnemonicRevealScreen)),
      )!;

      expect(
        l10n.mnemonicRevealPageTitle,
        locale.languageCode == 'sl' ? 'Fraza' : 'Phrase',
      );
      expect(
        l10n.mnemonicRevealPrivacyWarning,
        locale.languageCode == 'sl'
            ? 'To obnovitveno frazo ohrani zasebno'
            : 'Keep this recovery phrase private',
      );
      _expectRevealTitle(tester, l10n);
      expect(find.text(l10n.mnemonicRevealPrivacyWarning), findsOneWidget);
      expect(find.text(l10n.walletRecoveryPhraseWalletUnknown), findsOneWidget);
      await tester.tap(find.text(l10n.mnemonicRevealShowButton));
      await tester.pumpAndSettle();
      _expectRevealTitle(tester, l10n);
      expect(find.text(l10n.mnemonicRevealPrivacyWarning), findsOneWidget);
      expect(find.text('alpha'), findsOneWidget);
    });
  }

  testWidgets('an unknown wallet phrase can be shown and copied but not saved',
      (tester) async {
    var completed = 0;
    String? clipboardText;
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      SystemChannels.platform,
      (call) async {
        if (call.method == 'Clipboard.setData') {
          clipboardText =
              (call.arguments as Map<Object?, Object?>)['text'] as String?;
        } else if (call.method == 'Clipboard.getData') {
          return <String, Object?>{'text': clipboardText};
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

    final gate = _QueuedSecurityGateProvider(<bool>[true, true, true]);
    final wallet = _FakeWalletProvider(mnemonic: mnemonic, stored: [
      const StoredRecoveryPhrase(phrase: mnemonic, walletAddress: ''),
    ]);
    await tester.pumpWidget(
      MultiProvider(
        providers: [
          ChangeNotifierProvider<ThemeProvider>(create: (_) => ThemeProvider()),
          ChangeNotifierProvider<SecurityGateProvider>.value(value: gate),
          ChangeNotifierProvider<WalletProvider>.value(value: wallet),
        ],
        child: MaterialApp(
          locale: const Locale('en'),
          supportedLocales: AppLocalizations.supportedLocales,
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          home: Scaffold(
            body: MnemonicRevealContent(
              embedded: true,
              onCompleted: () => completed++,
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    final l10n = AppLocalizations.of(tester.element(find.byType(Scaffold)))!;

    expect(find.text(l10n.walletRecoveryPhraseWalletUnknown), findsOneWidget);
    expect(find.text(l10n.walletBackupConfirmAction), findsNothing);
    expect(find.text(l10n.mnemonicRevealShowButton), findsOneWidget);
    expect(find.text(l10n.commonCopy), findsOneWidget);
    expect(find.text(l10n.commonRetry), findsOneWidget);
    expect(completed, 0);
    expect(wallet.markedBackedUp, isFalse);

    await tester.tap(find.text(l10n.commonCopy));
    await tester.pumpAndSettle();
    expect(clipboardText, mnemonic);
    expect(gate.checks, 2);
    expect(find.text('alpha'), findsNothing);

    await tester.tap(find.text(l10n.mnemonicRevealShowButton));
    await tester.pumpAndSettle();
    expect(find.text('alpha'), findsOneWidget);
    expect(gate.checks, 3);
    expect(completed, 0);
    expect(wallet.markedBackedUp, isFalse);
    await tester.pump(const Duration(seconds: 61));
    await tester.pump();
    expect(clipboardText, isEmpty);
    expect(gate.checks, 3);
    expect(completed, 0);
    expect(wallet.markedBackedUp, isFalse);
  });

  testWidgets('does not report saved when the mark did not stick',
      (tester) async {
    var completed = 0;
    final wallet = _FakeWalletProvider(mnemonic: mnemonic, stored: [
      const StoredRecoveryPhrase(
        phrase: mnemonic,
        walletAddress: 'KnownWallet2222222222222222222222222',
      ),
    ])
      ..markResult = false;
    await tester.pumpWidget(
      MultiProvider(
        providers: [
          ChangeNotifierProvider<ThemeProvider>(create: (_) => ThemeProvider()),
          ChangeNotifierProvider<SecurityGateProvider>.value(
              value: _QueuedSecurityGateProvider([])),
          ChangeNotifierProvider<WalletProvider>.value(value: wallet),
        ],
        child: MaterialApp(
          locale: const Locale('en'),
          supportedLocales: AppLocalizations.supportedLocales,
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          home: Scaffold(
            body: MnemonicRevealContent(
              embedded: true,
              onCompleted: () => completed++,
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    final l10n = AppLocalizations.of(tester.element(find.byType(Scaffold)))!;

    await tester.tap(find.text(l10n.mnemonicRevealShowButton));
    await tester.pumpAndSettle();
    await tester.tap(find.text(l10n.walletBackupConfirmAction));
    await tester.pumpAndSettle();

    expect(wallet.markedBackedUp, isTrue);
    expect(completed, 0);
    expect(find.text(l10n.walletBackupNotSavedToast), findsOneWidget);
    expect(find.text(l10n.walletBackupMarkedCompleteToast), findsNothing);
  });

  testWidgets('a phrase that is not there says so, and can be asked again',
      (tester) async {
    final wallet = _FakeWalletProvider(mnemonic: mnemonic, stored: [
      null,
      const StoredRecoveryPhrase(phrase: mnemonic, walletAddress: ''),
    ]);
    await tester.pumpWidget(
        _buildApp(gate: _QueuedSecurityGateProvider([]), wallet: wallet));
    await tester.pumpAndSettle();
    final l10n =
        AppLocalizations.of(tester.element(find.byType(MnemonicRevealScreen)))!;

    expect(find.text(l10n.mnemonicRevealNotFound), findsOneWidget);
    await tester.tap(find.text(l10n.commonRetry));
    await tester.pumpAndSettle();
    expect(find.text(l10n.mnemonicRevealNotFound), findsNothing);
    expect(find.text(l10n.walletRecoveryPhraseWalletUnknown), findsOneWidget);
    expect(find.text(l10n.mnemonicRevealShowButton), findsOneWidget);
  });
}
