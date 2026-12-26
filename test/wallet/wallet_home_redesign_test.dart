import 'dart:io';
import 'dart:ui' as ui;

import 'package:art_kubus/config/config.dart';
import 'package:art_kubus/models/wallet.dart';
import 'package:art_kubus/providers/wallet_provider.dart';
import 'package:art_kubus/screens/web3/wallet/wallet_home.dart';
import 'package:art_kubus/widgets/common/kubus_cube.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:provider/single_child_widget.dart';

import '../support/product_surface_harness.dart';
import '../support/qa_font_loader.dart';

const _address = 'A8FtJ7fvJHZfsmMLfT85rTE6itNCf4qu26A4nU9LeCZ2';

class _WalletHomeProvider extends WalletProvider {
  _WalletHomeProvider({
    required this.walletAuthority,
    this.loadError,
    this.balanceVisible = true,
    this.network = 'devnet',
    this.phase = WalletSessionPhase.ready,
    List<Token> tokens = const <Token>[],
    List<WalletTransaction> transactions = const <WalletTransaction>[],
  })  : _tokens = tokens,
        _transactions = transactions,
        super(deferInit: true) {
    setCurrentWalletAddressForTesting(walletAuthority.walletAddress);
  }

  final WalletAuthoritySnapshot walletAuthority;
  final String? loadError;
  bool balanceVisible;
  final String network;
  final WalletSessionPhase phase;
  final List<Token> _tokens;
  final List<WalletTransaction> _transactions;

  @override
  WalletAuthoritySnapshot get authority => walletAuthority;

  @override
  bool get isLoading => false;

  @override
  WalletSessionPhase get sessionPhase => phase;

  @override
  bool get isBalanceVisible => balanceVisible;

  @override
  void toggleBalanceVisibility() {
    balanceVisible = !balanceVisible;
    notifyListeners();
  }

  @override
  String? get lastError => loadError;

  @override
  String get currentSolanaNetwork => network;

  @override
  List<Token> get tokens => List<Token>.unmodifiable(_tokens);

  @override
  List<WalletTransaction> get transactions =>
      List<WalletTransaction>.unmodifiable(_transactions);

  @override
  List<WalletTransaction> getRecentTransactions({int limit = 10}) =>
      _transactions.take(limit).toList(growable: false);

  @override
  bool get hasFiatValuation => false;
}

WalletAuthoritySnapshot _readyAuthority({
  bool canSign = true,
  bool hasBackup = true,
  bool backupStatusKnown = true,
  bool hasPasskey = false,
  bool recoveryNeeded = false,
}) {
  return WalletAuthoritySnapshot(
    state: recoveryNeeded
        ? WalletAuthorityState.recoveryNeeded
        : canSign
            ? WalletAuthorityState.localSignerReady
            : WalletAuthorityState.walletReadOnly,
    signerSource: canSign ? WalletSignerSource.local : WalletSignerSource.none,
    walletAddress: _address,
    hasLocalSigner: canSign,
    hasExternalSigner: false,
    externalWalletConnected: false,
    externalWalletName: null,
    hasEncryptedBackup: hasBackup,
    encryptedBackupStatusKnown: backupStatusKnown,
    hasPasskeyProtection: hasPasskey,
    mnemonicBackupRequired: false,
    recoveryNeeded: recoveryNeeded,
  );
}

void main() {
  testWidgets('wallet drawing coordinates match the 1440 desktop frame',
      (tester) async {
    final wallet = _WalletHomeProvider(walletAuthority: _readyAuthority());
    final errors = await pumpProductSurface(
      tester,
      child: const WalletHome(),
      size: const Size(1440, 980),
      extraProviders: <SingleChildWidget>[
        ChangeNotifierProvider<WalletProvider>.value(value: wallet),
      ],
    );

    expect(errors, isEmpty);
    void expectAt(Key key, Offset expected) {
      final actual = tester.getTopLeft(find.byKey(key));
      expect(actual.dx, closeTo(expected.dx, 1));
      expect(actual.dy, closeTo(expected.dy, 1));
    }

    expectAt(const Key('wallet_home_title'), const Offset(144, 34));
    expectAt(const Key('wallet_home_kub8_label'), const Offset(419, 72));
    expectAt(const Key('wallet_home_action_stair'), const Offset(419, 430));
    expectAt(const Key('wallet_home_safety_heading'), const Offset(920, 82));
    expectAt(const Key('wallet_home_lately_heading'), const Offset(920, 430));

    final stairPlaces = <String, Offset>{
      'send': const Offset(419, 430),
      'receive': const Offset(541, 500.4),
    };
    if (AppConfig.isFeatureEnabled('tokenSwap')) {
      stairPlaces.addAll(<String, Offset>{
        'swap': const Offset(663, 570.9),
        'editions': const Offset(785, 641.3),
      });
    } else {
      stairPlaces['editions'] = const Offset(663, 570.9);
    }
    for (final entry in stairPlaces.entries) {
      final cube = find.byWidgetPredicate(
        (widget) => widget is KubusCube && widget.item.id == entry.key,
      );
      expect(tester.getTopLeft(cube).dx, closeTo(entry.value.dx, 1));
      expect(tester.getTopLeft(cube).dy, closeTo(entry.value.dy, 1));
    }
  });

  testWidgets('loaded wallet frames at the drawn sizes', (tester) async {
    await tester.runAsync(QaFontLoader.ensureLoaded);
    final folder = Platform.environment['KUBUS_P23_FRAMES'];
    Token token(String symbol, String name, double balance) => Token(
          id: 'spl_$symbol',
          name: name,
          symbol: symbol,
          type: TokenType.erc20,
          balance: balance,
          value: 0,
          changePercentage: 0,
          contractAddress: 'mint-$symbol',
          decimals: 6,
          network: 'Solana',
        );
    for (final size in const [Size(1440, 900), Size(390, 844)]) {
      final wallet = _WalletHomeProvider(
        walletAuthority: _readyAuthority(),
        tokens: <Token>[
          token('KUB8', 'kubus', 124.5),
          token('SOL', 'Solana', 0.42),
        ],
        transactions: <WalletTransaction>[
          WalletTransaction(
            id: 'receive',
            signature: 'fake-signature',
            type: TransactionType.receive,
            status: TransactionStatus.confirmed,
            direction: WalletTransactionDirection.incoming,
            token: 'KUB8',
            amount: 2,
            timestamp: DateTime(2026, 12, 20),
          ),
        ],
      );
      final previousOnError = FlutterError.onError;
      final errors = await pumpProductSurface(
        tester,
        child: const WalletHome(),
        size: size,
        extraProviders: <SingleChildWidget>[
          ChangeNotifierProvider<WalletProvider>.value(value: wallet),
        ],
      );
      FlutterError.onError = previousOnError;
      await tester.pump(const Duration(seconds: 1));
      expect(errors, isEmpty);
      if (folder != null) {
        final root = tester.binding.rootElement!.renderObject!;
        await tester.runAsync(() async {
          final image =
              await (root.debugLayer! as OffsetLayer).toImage(root.paintBounds);
          final data = await image.toByteData(format: ui.ImageByteFormat.png);
          image.dispose();
          File(
              '$folder/wallet-${size.width.toInt()}x${size.height.toInt()}.png')
            ..parent.createSync(recursive: true)
            ..writeAsBytesSync(data!.buffer.asUint8List());
        });
      }
    }
  });

  testWidgets('wallet desktop columns stay readable at 1024 and 200 percent',
      (tester) async {
    final wallet = _WalletHomeProvider(walletAuthority: _readyAuthority());
    final errors = await pumpProductSurface(
      tester,
      child: const WalletHome(),
      size: const Size(1024, 900),
      textScale: 2,
      extraProviders: <SingleChildWidget>[
        ChangeNotifierProvider<WalletProvider>.value(value: wallet),
      ],
    );

    expect(errors, isEmpty);
    expect(tester.takeException(), isNull);
  });

  testWidgets('phone More toggles balance visibility on the same page',
      (tester) async {
    final wallet = _WalletHomeProvider(
      walletAuthority: _readyAuthority(),
      balanceVisible: false,
    );
    final previousOnError = FlutterError.onError;
    await pumpProductSurface(
      tester,
      child: const WalletHome(),
      size: const Size(390, 1200),
      extraProviders: <SingleChildWidget>[
        ChangeNotifierProvider<WalletProvider>.value(value: wallet),
      ],
    );
    FlutterError.onError = previousOnError;

    expect(find.text('••••'), findsNWidgets(2));
    await tester.tap(find.byTooltip('More'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Show balances'));
    // The menu closes first and runs its item on the next frame.
    await tester.pumpAndSettle();

    expect(find.text('0.00'), findsOneWidget);
    expect(find.text('0.000'), findsOneWidget);
  });

  testWidgets('a known wallet stands while its balances are still read',
      (tester) async {
    final wallet = _WalletHomeProvider(
      walletAuthority: _readyAuthority(),
      phase: WalletSessionPhase.restoring,
    );
    await pumpProductSurface(
      tester,
      child: const WalletHome(),
      size: const Size(1440, 980),
      extraProviders: <SingleChildWidget>[
        ChangeNotifierProvider<WalletProvider>.value(value: wallet),
      ],
    );

    expect(find.byKey(const Key('wallet_home_action_stair')), findsOneWidget);
    // A balance nobody has read yet is not zero.
    expect(find.text('0.00'), findsNothing);
    expect(find.text('0.000'), findsNothing);
    expect(find.text('–'), findsNWidgets(2));
  });

  testWidgets('production network has no test-network label', (tester) async {
    final wallet = _WalletHomeProvider(
      walletAuthority: _readyAuthority(),
      network: 'mainnet-beta',
    );
    await pumpProductSurface(
      tester,
      child: const WalletHome(),
      size: const Size(1440, 980),
      extraProviders: <SingleChildWidget>[
        ChangeNotifierProvider<WalletProvider>.value(value: wallet),
      ],
    );

    expect(find.text('Test network'), findsNothing);
  });

  testWidgets('unknown protection is not shown as complete', (tester) async {
    final wallet = _WalletHomeProvider(
      walletAuthority: _readyAuthority(
        hasBackup: false,
        backupStatusKnown: false,
        hasPasskey: false,
      ),
    );
    await pumpProductSurface(
      tester,
      child: const WalletHome(),
      size: const Size(1440, 980),
      extraProviders: <SingleChildWidget>[
        ChangeNotifierProvider<WalletProvider>.value(value: wallet),
      ],
    );

    expect(
      find.byKey(const Key('wallet_home_security_backup_check')),
      findsNothing,
    );
    expect(
      find.byKey(const Key('wallet_home_security_passkey_check')),
      findsNothing,
    );
    expect(find.text('Unknown'), findsAtLeastNWidgets(2));
  });

  testWidgets('recovery warning stands before the signing setup row',
      (tester) async {
    final wallet = _WalletHomeProvider(
      walletAuthority: _readyAuthority(
        canSign: false,
        hasBackup: false,
        recoveryNeeded: true,
      ),
    );
    await pumpProductSurface(
      tester,
      child: const WalletHome(),
      size: const Size(1440, 980),
      extraProviders: <SingleChildWidget>[
        ChangeNotifierProvider<WalletProvider>.value(value: wallet),
      ],
    );

    final warning = tester.getTopLeft(
      find.byKey(const Key('wallet_home_recovery_warning')),
    );
    final signing = tester.getTopLeft(
      find.byKey(const ValueKey<String>('entry:wallet_home_safety_sign')),
    );
    expect(warning.dy, lessThan(signing.dy));
  });

  testWidgets('failed activity read keeps prior rows and offers retry first',
      (tester) async {
    final previous = WalletTransaction(
      id: 'old-receive',
      signature: 'fake-signature',
      type: TransactionType.receive,
      status: TransactionStatus.confirmed,
      direction: WalletTransactionDirection.incoming,
      token: 'KUB8',
      amount: 2,
      timestamp: DateTime(2026, 12, 20),
    );
    final wallet = _WalletHomeProvider(
      walletAuthority: _readyAuthority(),
      loadError: 'private error text must never appear',
      transactions: <WalletTransaction>[previous],
    );
    final errors = await pumpProductSurface(
      tester,
      child: const WalletHome(),
      size: const Size(1440, 980),
      extraProviders: <SingleChildWidget>[
        ChangeNotifierProvider<WalletProvider>.value(value: wallet),
      ],
    );

    expect(errors, isEmpty);
    expect(find.text('This did not load.', findRichText: true), findsOneWidget);
    expect(find.text('Retry'), findsOneWidget);
    expect(find.text('private error text must never appear'), findsNothing);
    expect(
      find.byKey(const ValueKey<String>('entry:old-receive')),
      findsOneWidget,
    );
  });
}
