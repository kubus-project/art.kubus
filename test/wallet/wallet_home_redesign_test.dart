import 'dart:async';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:art_kubus/widgets/navigation/kubus_island.dart';
import 'package:art_kubus/widgets/common/kubus_square_title.dart';
import 'package:art_kubus/config/config.dart';
import 'package:art_kubus/screens/desktop/web3/desktop_connect_wallet_screen.dart';
import 'package:art_kubus/screens/web3/wallet/connectwallet_screen.dart';
import 'package:art_kubus/utils/activity_navigation.dart';
import 'package:art_kubus/l10n/app_localizations.dart';
import 'package:art_kubus/models/wallet.dart';
import 'package:art_kubus/providers/wallet_provider.dart';
import 'package:art_kubus/screens/web3/wallet/wallet_home.dart';
import 'package:art_kubus/widgets/common/kubus_cube.dart';
import 'package:art_kubus/widgets/common/kubus_icon.dart';
import 'package:art_kubus/widgets/common/kubus_sheet.dart';
import 'package:art_kubus/widgets/navigation/kubus_page.dart';
import 'package:art_kubus/widgets/wallet_transaction_card.dart';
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
  int refreshCount = 0;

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
  bool get holdingsReadFailed => loadError != null;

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

  @override
  Future<void> refreshData() async {
    refreshCount++;
  }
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

WalletAuthoritySnapshot _noWalletAuthority() => const WalletAuthoritySnapshot(
      state: WalletAuthorityState.noWallet,
      signerSource: WalletSignerSource.none,
      walletAddress: null,
      hasLocalSigner: false,
      hasExternalSigner: false,
      externalWalletConnected: false,
      externalWalletName: null,
      hasEncryptedBackup: false,
      encryptedBackupStatusKnown: false,
      hasPasskeyProtection: false,
      mnemonicBackupRequired: false,
      recoveryNeeded: false,
    );

class _RouteCounter extends NavigatorObserver {
  int pushes = 0;
  int replacements = 0;

  @override
  void didPush(Route<dynamic> route, Route<dynamic>? previousRoute) {
    pushes++;
  }

  @override
  void didReplace({Route<dynamic>? newRoute, Route<dynamic>? oldRoute}) {
    replacements++;
  }
}

/// The surface collects layout errors in its own error handler; a failing
/// `expect` afterwards needs the test's handler back.
Future<List<String>> _pumped(Future<List<String>> Function() pump) async {
  final handler = FlutterError.onError;
  final errors = await pump();
  FlutterError.onError = handler;
  return errors;
}

void main() {
  testWidgets('wallet drawing coordinates match the 1440 desktop frame',
      (tester) async {
    await tester.runAsync(QaFontLoader.ensureLoaded);
    final wallet = _WalletHomeProvider(walletAuthority: _readyAuthority());
    final errors = await _pumped(() => pumpProductSurface(
          tester,
          child: const WalletHome(),
          size: const Size(1440, 980),
          extraProviders: <SingleChildWidget>[
            ChangeNotifierProvider<WalletProvider>.value(value: wallet),
          ],
        ));

    expect(errors, isEmpty);
    void expectAt(Key key, Offset expected) {
      final actual = tester.getTopLeft(find.byKey(key));
      expect(actual.dx, closeTo(expected.dx, 1));
      expect(actual.dy, closeTo(expected.dy, 1));
    }

    expectAt(const Key('wallet_home_title'), const Offset(144, 34));
    // The network's name and the options beside it share one middle.
    expect(tester.getCenter(find.text('Test network').first).dy,
        closeTo(34 + 24, 1));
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

  testWidgets('a long title keeps clear of the balance beside it',
      (tester) async {
    await tester.runAsync(QaFontLoader.ensureLoaded);
    for (final width in const <double>[1024, 1440, 2000]) {
      for (final locale in AppLocalizations.supportedLocales) {
        final wallet = _WalletHomeProvider(walletAuthority: _readyAuthority());
        final errors = await _pumped(() => pumpProductSurface(
              tester,
              child: const WalletHome(),
              locale: locale,
              size: Size(width, 980),
              extraProviders: <SingleChildWidget>[
                ChangeNotifierProvider<WalletProvider>.value(value: wallet),
              ],
            ));
        expect(errors, isEmpty);
        final title =
            tester.getRect(find.byKey(const Key('wallet_home_title')));
        final label =
            tester.getRect(find.byKey(const Key('wallet_home_kub8_label')));
        final balance =
            tester.getRect(find.byKey(const Key('wallet_home_kub8_balance')));
        final name = '$locale at $width';
        final word = KubusSquareTitle.rampOf(
          tester.element(find.byKey(const Key('wallet_home_title'))),
          AppLocalizations.of(tester.element(find.byType(WalletHome)))!
              .walletHomeTitle,
          slant: KubusSlant.rising,
          room: double.infinity,
        )!;
        expect(label.left, greaterThan(title.left + word.width), reason: name);
        expect(balance.left, greaterThan(title.left + word.width),
            reason: name);
      }
    }
  });

  for (final size in const [
    Size(1100, 834),
    Size(1440, 900),
    Size(2000, 900)
  ]) {
    testWidgets('with large text nothing stands over another part at $size',
        (tester) async {
      await tester.runAsync(QaFontLoader.ensureLoaded);
      Token token(String symbol, String name) => Token(
            id: 'spl_$symbol',
            name: name,
            symbol: symbol,
            type: TokenType.erc20,
            balance: 124.5,
            value: 0,
            changePercentage: 0,
            contractAddress: 'mint-$symbol',
            decimals: 6,
            network: 'Solana',
          );
      final wallet = _WalletHomeProvider(
        walletAuthority: _readyAuthority(),
        tokens: [token('KUB8', 'kubus'), token('SOL', 'Solana')],
        transactions: [
          for (var i = 0; i < 4; i++)
            WalletTransaction(
              id: 'receive-$i',
              signature: 'signature-$i',
              type: TransactionType.receive,
              status: TransactionStatus.confirmed,
              direction: WalletTransactionDirection.incoming,
              token: 'KUB8',
              amount: 2,
              timestamp: DateTime(2026, 12, 20 - i),
            ),
        ],
      );
      final previousOnError = FlutterError.onError;
      final errors = await _pumped(() => pumpProductSurface(
            tester,
            child: const WalletHome(),
            size: size,
            textScale: 2,
            extraProviders: <SingleChildWidget>[
              ChangeNotifierProvider<WalletProvider>.value(value: wallet),
            ],
          ));
      FlutterError.onError = previousOnError;
      await tester.pump(const Duration(seconds: 1));
      expect(errors, isEmpty);
      final lines = <(String, Rect)>[
        for (final element in find
            .descendant(
                of: find.byType(WalletHome), matching: find.byType(RichText))
            .evaluate())
          if ((element.widget as RichText).text.toPlainText().trim().isNotEmpty)
            (
              (element.widget as RichText).text.toPlainText(),
              tester.getRect(find.byWidget(element.widget)).deflate(1),
            ),
      ];
      expect(lines.length, greaterThan(8));
      for (var i = 0; i < lines.length; i++) {
        for (var j = i + 1; j < lines.length; j++) {
          expect(lines[i].$2.overlaps(lines[j].$2), isFalse,
              reason: '${lines[i]} and ${lines[j]}');
        }
      }
    });
  }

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
      final errors = await _pumped(() => pumpProductSurface(
            tester,
            child: const WalletHome(),
            size: size,
            extraProviders: <SingleChildWidget>[
              ChangeNotifierProvider<WalletProvider>.value(value: wallet),
            ],
          ));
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
    final errors = await _pumped(() => pumpProductSurface(
          tester,
          child: const WalletHome(),
          size: const Size(1024, 900),
          textScale: 2,
          extraProviders: <SingleChildWidget>[
            ChangeNotifierProvider<WalletProvider>.value(value: wallet),
          ],
        ));
    expect(errors, isEmpty);
    expect(tester.takeException(), isNull);
  });

  testWidgets('phone More toggles balance visibility on the same page',
      (tester) async {
    // The loading marks move for as long as nothing has answered.
    tester.platformDispatcher.accessibilityFeaturesTestValue =
        const FakeAccessibilityFeatures(disableAnimations: true);
    addTearDown(tester.platformDispatcher.clearAccessibilityFeaturesTestValue);
    final wallet = _WalletHomeProvider(
      walletAuthority: _readyAuthority(),
      balanceVisible: false,
    );
    final previousOnError = FlutterError.onError;
    await _pumped(() => pumpProductSurface(
          tester,
          child: const WalletHome(),
          size: const Size(390, 1200),
          extraProviders: <SingleChildWidget>[
            ChangeNotifierProvider<WalletProvider>.value(value: wallet),
          ],
        ));
    FlutterError.onError = previousOnError;

    expect(find.text('••••'), findsNWidgets(3));
    await tester.tap(find.byTooltip('More'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Show balances'));
    // The menu closes first and runs its item on the next frame.
    await tester.pumpAndSettle();

    // A wallet with no token rows has not returned a balance value yet.
    expect(find.text('0'), findsNothing);
    // KUB8, SOL and the editions.
    expect(find.text('–'), findsNWidgets(3));
  });

  testWidgets('a known wallet stands while its balances are still read',
      (tester) async {
    final wallet = _WalletHomeProvider(
      walletAuthority: _readyAuthority(),
      phase: WalletSessionPhase.restoring,
    );
    await _pumped(() => pumpProductSurface(
          tester,
          child: const WalletHome(),
          size: const Size(1440, 980),
          extraProviders: <SingleChildWidget>[
            ChangeNotifierProvider<WalletProvider>.value(value: wallet),
          ],
        ));

    expect(find.byKey(const Key('wallet_home_action_stair')), findsOneWidget);
    // A balance nobody has read yet is not zero.
    expect(find.text('0'), findsNothing);
    // KUB8, SOL and the editions.
    expect(find.text('–'), findsNWidgets(3));
  });

  testWidgets('a known phone wallet stands while its balances are still read',
      (tester) async {
    final wallet = _WalletHomeProvider(
      walletAuthority: _readyAuthority(),
      phase: WalletSessionPhase.restoring,
    );
    final errors = await _pumped(() => pumpProductSurface(
          tester,
          child: const WalletHome(),
          size: const Size(390, 844),
          extraProviders: <SingleChildWidget>[
            ChangeNotifierProvider<WalletProvider>.value(value: wallet),
          ],
        ));
    final l10n = AppLocalizations.of(tester.element(find.byType(WalletHome)))!;

    expect(errors, isEmpty);
    expect(find.byKey(const Key('wallet_home_action_stair')), findsOneWidget);
    expect(find.byKey(const Key('wallet_home_kub8_balance')), findsOneWidget);
    expect(find.text(l10n.walletHomeLoadingLabel), findsNothing);
    expect(find.text('0'), findsNothing);
    // KUB8, SOL and the editions.
    expect(find.text('–'), findsNWidgets(3));
  });

  testWidgets('phone wallet fits at 390 in both themes and languages',
      (tester) async {
    for (final brightness in Brightness.values) {
      for (final locale in const <Locale>[Locale('en'), Locale('sl')]) {
        final wallet = _WalletHomeProvider(
          walletAuthority: _readyAuthority(),
          transactions: <WalletTransaction>[
            WalletTransaction(
              id: 'phone-receive',
              signature: 'fake-signature-one',
              type: TransactionType.receive,
              status: TransactionStatus.confirmed,
              direction: WalletTransactionDirection.incoming,
              token: 'KUB8',
              amount: 2,
              timestamp: DateTime(2026, 12, 20),
            ),
            WalletTransaction(
              id: 'phone-send',
              signature: 'fake-signature-two',
              type: TransactionType.send,
              status: TransactionStatus.confirmed,
              direction: WalletTransactionDirection.outgoing,
              token: 'SOL',
              amount: 0.25,
              timestamp: DateTime(2026, 12, 19),
            ),
          ],
        );
        final errors = await _pumped(() => pumpProductSurface(
              tester,
              child: const WalletHome(),
              size: const Size(390, 844),
              locale: locale,
              brightness: brightness,
              extraProviders: <SingleChildWidget>[
                ChangeNotifierProvider<WalletProvider>.value(value: wallet),
              ],
            ));
        final l10n =
            AppLocalizations.of(tester.element(find.byType(WalletHome)))!;

        expect(
          errors,
          isEmpty,
          reason: '${brightness.name}/${locale.languageCode}',
        );
        expect(tester.takeException(), isNull);
        expect(find.byType(KubusPage), findsOneWidget);
        expect(find.byTooltip(l10n.commonMore), findsOneWidget);
        // The head and the Network row use the same words (V3 point 11e).
        expect(find.text(l10n.walletHomeTestNetworkLabel), findsNWidgets(2));
        expect(
          tester.getTopLeft(find.byTooltip(l10n.commonMore)).dy,
          lessThan(
            tester
                .getTopLeft(
                  find.text(l10n.walletHomeTestNetworkLabel).first,
                )
                .dy,
          ),
        );
        expect(
          find.byKey(const Key('wallet_home_action_stair')),
          findsOneWidget,
        );
        expect(
          find.byKey(const Key('wallet_home_safety_heading')),
          findsOneWidget,
        );
        expect(
          find.byKey(const Key('wallet_home_lately_heading')),
          findsOneWidget,
        );
        expect(
          find.byKey(const ValueKey<String>('entry:phone-receive')),
          findsOneWidget,
        );
        expect(
          find.byKey(const ValueKey<String>('entry:phone-send')),
          findsOneWidget,
        );
        final actionIds = AppConfig.isFeatureEnabled('tokenSwap')
            ? <String>['send', 'receive', 'swap', 'editions']
            : <String>['send', 'receive', 'editions'];
        final stair = tester.getTopLeft(
          find.byKey(const Key('wallet_home_action_stair')),
        );
        for (final (index, id) in actionIds.indexed) {
          final cube = find.byWidgetPredicate(
            (widget) => widget is KubusCube && widget.item.id == id,
          );
          final topLeft = tester.getTopLeft(cube);
          final drawnCube = tester.widget<KubusCube>(cube);
          expect(topLeft.dx, closeTo(stair.dx + 88 * index, 1));
          expect(topLeft.dy, closeTo(stair.dy + 50.8 * index, 1));
          expect(KubusCube.edgeFor(drawnCube.width), closeTo(48, 0.1));
        }
      }
    }
  });

  testWidgets('phone action labels keep their icons above 1.3 text scale',
      (tester) async {
    final wallet = _WalletHomeProvider(walletAuthority: _readyAuthority());
    final errors = await _pumped(() => pumpProductSurface(
          tester,
          child: const WalletHome(),
          size: const Size(390, 844),
          textScale: 1.4,
          extraProviders: <SingleChildWidget>[
            ChangeNotifierProvider<WalletProvider>.value(value: wallet),
          ],
        ));

    expect(errors, isEmpty);
    expect(find.byKey(const Key('wallet_home_action_rows')), findsOneWidget);
    for (final id in <String>['send', 'receive', 'editions']) {
      final row = find.byKey(Key('wallet_home_action_row_$id'));
      expect(row, findsOneWidget);
      expect(
        find.descendant(of: row, matching: find.byType(KubusIcon)),
        findsOneWidget,
      );
    }
    if (AppConfig.isFeatureEnabled('tokenSwap')) {
      final row = find.byKey(const Key('wallet_home_action_row_swap'));
      expect(row, findsOneWidget);
      expect(
        find.descendant(of: row, matching: find.byType(KubusIcon)),
        findsOneWidget,
      );
    }
  });

  testWidgets('phone wallet actions are reachable and each tapped once',
      (tester) async {
    // The loading marks move for as long as nothing has answered.
    tester.platformDispatcher.accessibilityFeaturesTestValue =
        const FakeAccessibilityFeatures(disableAnimations: true);
    addTearDown(tester.platformDispatcher.clearAccessibilityFeaturesTestValue);
    final wallet = _WalletHomeProvider(
      walletAuthority: _readyAuthority(
        canSign: true,
        hasBackup: false,
        recoveryNeeded: true,
      ),
      transactions: <WalletTransaction>[
        WalletTransaction(
          id: 'phone-action-one',
          signature: 'fake-signature-one',
          type: TransactionType.receive,
          status: TransactionStatus.confirmed,
          direction: WalletTransactionDirection.incoming,
          token: 'KUB8',
          amount: 2,
          timestamp: DateTime(2026, 12, 20),
        ),
        WalletTransaction(
          id: 'phone-action-two',
          signature: 'fake-signature-two',
          type: TransactionType.send,
          status: TransactionStatus.confirmed,
          direction: WalletTransactionDirection.outgoing,
          token: 'SOL',
          amount: 0.25,
          timestamp: DateTime(2026, 12, 19),
        ),
      ],
    );
    final navigatorKey = GlobalKey<NavigatorState>();
    final routes = _RouteCounter();
    await _pumped(() => pumpProductSurface(
          tester,
          child: const WalletHome(),
          size: const Size(390, 844),
          extraProviders: <SingleChildWidget>[
            ChangeNotifierProvider<WalletProvider>.value(value: wallet),
          ],
          navigatorKey: navigatorKey,
          navigatorObservers: <NavigatorObserver>[routes],
          routes: <String, WidgetBuilder>{
            '/connect-wallet': (_) => const SizedBox(key: Key('connect-route')),
            '/import-wallet': (_) => const SizedBox(key: Key('import-route')),
            '/wallet/availability-node': (_) =>
                const SizedBox(key: Key('availability-route')),
          },
        ));
    final l10n = AppLocalizations.of(tester.element(find.byType(WalletHome)))!;
    final refreshBaseline = wallet.refreshCount;
    final recovery = tester.getTopLeft(
      find.byKey(const Key('wallet_home_recovery_warning')),
    );
    final balance = tester.getTopLeft(
      find.byKey(const Key('wallet_home_kub8_label')),
    );
    expect(recovery.dy, lessThan(balance.dy));

    Future<void> tapRouteOnce(Finder finder) async {
      final before = routes.pushes;
      // In the middle of the page: clear of the head and of the island.
      if (Scrollable.maybeOf(tester.element(finder)) != null) {
        await Scrollable.ensureVisible(tester.element(finder), alignment: 0.5);
        await tester.pumpAndSettle();
      }
      await tester.tap(finder);
      expect(routes.pushes, before + 1, reason: '$finder');
      // Gone before it is built: the opened pages have tests of their own.
      navigatorKey.currentState!.pop();
      await tester.pumpAndSettle();
    }

    Future<void> openMenu() async {
      // The head scrolls away with the page: back to the top first.
      tester
          .state<ScrollableState>(find.byType(Scrollable).first)
          .position
          .jumpTo(0);
      await tester.pumpAndSettle();
      final more = find.byTooltip(l10n.commonMore);
      await tester.tap(more);
      await tester.pumpAndSettle();
    }

    Future<void> tapMenuRoute(String label) async {
      await openMenu();
      final before = routes.pushes;
      tester
          .widget<KubusOptionRow>(find.widgetWithText(KubusOptionRow, label))
          .onTap!();
      await tester.pumpAndSettle();
      expect(routes.pushes, before + 1, reason: label);
      navigatorKey.currentState!.pop();
      await tester.pumpAndSettle();
      expect(find.byType(KubusOptionRow), findsNothing);
    }

    await tapRouteOnce(find.byKey(const Key('cube:send')));
    await tapRouteOnce(find.byKey(const Key('cube:receive')));
    if (AppConfig.isFeatureEnabled('tokenSwap')) {
      await tapRouteOnce(find.byKey(const Key('cube:swap')));
    }
    await tapRouteOnce(find.byKey(const Key('cube:editions')));
    // The words under a cube open what the cube opens.
    await tapRouteOnce(find.text(l10n.walletHomeEditionsAction));

    await tapRouteOnce(find.text(l10n.walletHomeSecureWalletAction));
    for (final id in <String>['backup', 'passkey']) {
      await tapRouteOnce(
        find.byKey(ValueKey<String>('entry:wallet_home_safety_$id')),
      );
    }
    await tapRouteOnce(find.text(l10n.walletHomeAllActivity));

    await tester.ensureVisible(find.byTooltip(l10n.walletCopyAddressTooltip));
    await tester.tap(find.byTooltip(l10n.walletCopyAddressTooltip));
    await tester.pump();

    await openMenu();
    await tester.tap(find.widgetWithText(KubusOptionRow, l10n.commonRefresh));
    await tester.pumpAndSettle();
    expect(wallet.refreshCount, refreshBaseline + 1);
    await tapMenuRoute(l10n.settingsTitle);
    await tapMenuRoute(l10n.walletHomeConnectAnotherAction);
    await tapMenuRoute(l10n.walletHomeImportWalletAction);
    await tapMenuRoute(l10n.walletHomeReceiveAction);
    await tapMenuRoute(l10n.availabilityNodeNavTitle);

    await openMenu();
    await tester.tap(
      find.widgetWithText(KubusOptionRow, l10n.walletHomeHideBalancesAction),
    );
    await tester.pumpAndSettle();
    expect(wallet.balanceVisible, isFalse);

    // Pulling reads the balances and the editions; both have to end.
    var refreshed = false;
    unawaited(tester
        .widget<RefreshIndicator>(find.byType(RefreshIndicator))
        .onRefresh()
        .whenComplete(() => refreshed = true));
    expect(wallet.refreshCount, refreshBaseline + 2);
    for (var i = 0; i < 40 && !refreshed; i++) {
      await tester.pump(const Duration(seconds: 1));
    }
    expect(refreshed, isTrue);
  });

  testWidgets('phone wallet without an address starts with its lede',
      (tester) async {
    final wallet = _WalletHomeProvider(walletAuthority: _noWalletAuthority());
    final navigatorKey = GlobalKey<NavigatorState>();
    final routes = _RouteCounter();
    final errors = await _pumped(() => pumpProductSurface(
          tester,
          child: const WalletHome(),
          size: const Size(390, 844),
          navigatorKey: navigatorKey,
          navigatorObservers: <NavigatorObserver>[routes],
          routes: <String, WidgetBuilder>{
            '/connect-wallet': (_) => const SizedBox(key: Key('connect-route')),
          },
          extraProviders: <SingleChildWidget>[
            ChangeNotifierProvider<WalletProvider>.value(value: wallet),
          ],
        ));
    final l10n = AppLocalizations.of(tester.element(find.byType(WalletHome)))!;
    final description = find.text(l10n.walletHomeSignedOutDescription);

    expect(errors, isEmpty);
    expect(find.byType(KubusPage), findsOneWidget);
    expect(find.byTooltip(l10n.commonMore), findsOneWidget);
    expect(description, findsOneWidget);
    expect(tester.getTopLeft(description).dy, lessThan(320));
    expect(find.text(l10n.authConnectWalletButton), findsOneWidget);
    expect(find.text(l10n.walletHomeSignedOutTitle), findsNothing);
    // The menu offers what fits somebody without a wallet.
    await tester.tap(find.byTooltip(l10n.commonMore));
    await tester.pumpAndSettle();
    expect(
        find.widgetWithText(KubusOptionRow, l10n.walletHomeImportWalletAction),
        findsOneWidget);
    for (final other in [
      l10n.walletHomeConnectAnotherAction,
      l10n.walletHomeHideBalancesAction,
      l10n.walletHomeReceiveAction,
    ]) {
      expect(find.widgetWithText(KubusOptionRow, other), findsNothing,
          reason: other);
    }
    await tester.tapAt(const Offset(195, 20));
    await tester.pumpAndSettle();
    expect(find.byType(KubusOptionRow), findsNothing);
    final before = routes.replacements;
    await tester.tap(find.text(l10n.authConnectWalletButton));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('connect-route')), findsOneWidget);
    // The wallet page stays under it, so closing the step leads back to it.
    expect(routes.replacements, before);
    navigatorKey.currentState!.pop();
    await tester.pumpAndSettle();
    expect(find.text(l10n.authConnectWalletButton), findsOneWidget);
  });

  // V3 point 11: with the warning standing, Send, Receive and Editions are
  // still on the first screen, clear of the island.
  testWidgets('phone wallet actions stand above the island on arrival',
      (tester) async {
    final wallet = _WalletHomeProvider(
      walletAuthority: _readyAuthority(
        canSign: false,
        hasBackup: false,
        recoveryNeeded: true,
      ),
    );
    await _pumped(() => pumpProductSurface(
          tester,
          child: const WalletHome(),
          size: const Size(390, 844),
          extraProviders: <SingleChildWidget>[
            ChangeNotifierProvider<WalletProvider>.value(value: wallet),
          ],
        ));
    final l10n = AppLocalizations.of(tester.element(find.byType(WalletHome)))!;
    final stair = tester.getRect(
      find.byKey(const Key('wallet_home_action_stair')),
    );
    expect(
      stair.bottom,
      lessThanOrEqualTo(tester.getRect(find.byType(KubusIsland)).top),
    );
    // The signing row says "not yet"; the warning alone says recovery.
    expect(find.text(l10n.walletSessionStateRecoveryNeeded), findsOneWidget);
    expect(find.text(l10n.walletHomeSafetySignNotYet), findsOneWidget);
    // The network row says the words the head says.
    expect(find.text(l10n.walletHomeTestNetworkLabel), findsNWidgets(2));
    expect(find.text('devnet'), findsNothing);
  });

  testWidgets('production network has no test-network label', (tester) async {
    final wallet = _WalletHomeProvider(
      walletAuthority: _readyAuthority(),
      network: 'mainnet-beta',
    );
    await _pumped(() => pumpProductSurface(
          tester,
          child: const WalletHome(),
          size: const Size(1440, 980),
          extraProviders: <SingleChildWidget>[
            ChangeNotifierProvider<WalletProvider>.value(value: wallet),
          ],
        ));

    expect(find.text('Test network'), findsNothing);

    final phoneWallet = _WalletHomeProvider(
      walletAuthority: _readyAuthority(),
      network: 'mainnet-beta',
    );
    await _pumped(() => pumpProductSurface(
          tester,
          child: const WalletHome(),
          size: const Size(390, 844),
          extraProviders: <SingleChildWidget>[
            ChangeNotifierProvider<WalletProvider>.value(value: phoneWallet),
          ],
        ));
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
    await _pumped(() => pumpProductSurface(
          tester,
          child: const WalletHome(),
          size: const Size(1440, 980),
          extraProviders: <SingleChildWidget>[
            ChangeNotifierProvider<WalletProvider>.value(value: wallet),
          ],
        ));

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
    await _pumped(() => pumpProductSurface(
          tester,
          child: const WalletHome(),
          size: const Size(1440, 980),
          extraProviders: <SingleChildWidget>[
            ChangeNotifierProvider<WalletProvider>.value(value: wallet),
          ],
        ));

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
    final errors = await _pumped(() => pumpProductSurface(
          tester,
          child: const WalletHome(),
          size: const Size(1440, 980),
          extraProviders: <SingleChildWidget>[
            ChangeNotifierProvider<WalletProvider>.value(value: wallet),
          ],
        ));

    expect(errors, isEmpty);
    expect(find.text('This did not load.', findRichText: true), findsOneWidget);
    expect(find.text('Retry'), findsOneWidget);
    expect(find.text('private error text must never appear'), findsNothing);
    // Unread balances are not an empty wallet.
    expect(
        find.text('Token balances will appear if this wallet receives assets.',
            findRichText: true),
        findsNothing);
    expect(find.text('0'), findsNothing);
    expect(
      find.byKey(const ValueKey<String>('entry:old-receive')),
      findsOneWidget,
    );
  });

  testWidgets('all activity says a failed read, never an empty history',
      (tester) async {
    final wallet = _WalletHomeProvider(
      walletAuthority: _readyAuthority(),
      loadError: 'private error text must never appear',
    );
    await _pumped(() => pumpProductSurface(
          tester,
          child: const WalletHome(),
          size: const Size(1440, 980),
          extraProviders: <SingleChildWidget>[
            ChangeNotifierProvider<WalletProvider>.value(value: wallet),
          ],
        ));
    final l10n = AppLocalizations.of(tester.element(find.byType(WalletHome)))!;
    await tester.tap(find.text(l10n.walletHomeAllActivity));
    await tester.pumpAndSettle();
    final sheet = find.byType(BottomSheet).evaluate().isNotEmpty
        ? find.byType(BottomSheet)
        : find.byType(Dialog);
    Finder inSheet(String text) => find.descendant(
        of: sheet, matching: find.text(text, findRichText: true));
    expect(inSheet(l10n.settingsNoTransactionsDescription), findsNothing);
    expect(inSheet(l10n.commonDidNotLoad), findsOneWidget);
    final before = wallet.refreshCount;
    await tester.tap(inSheet(l10n.commonRetry));
    await tester.pump();
    expect(wallet.refreshCount, before + 1);
    // The editions are read again with it.
    await tester.pump(const Duration(seconds: 30));
  });

  testWidgets('all activity keeps what was read and says that it is not all',
      (tester) async {
    final wallet = _WalletHomeProvider(
      walletAuthority: _readyAuthority(),
      loadError: 'private error text must never appear',
      transactions: <WalletTransaction>[
        WalletTransaction(
          id: 'old-receive',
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
    await _pumped(() => pumpProductSurface(
          tester,
          child: const WalletHome(),
          size: const Size(390, 844),
          extraProviders: <SingleChildWidget>[
            ChangeNotifierProvider<WalletProvider>.value(value: wallet),
          ],
        ));
    final l10n = AppLocalizations.of(tester.element(find.byType(WalletHome)))!;
    final all = find.text(l10n.walletHomeAllActivity);
    await tester.ensureVisible(all);
    await tester.pumpAndSettle();
    await tester.tap(all);
    await tester.pumpAndSettle();
    final sheet = find.byType(BottomSheet);
    expect(
      find.descendant(of: sheet, matching: find.byType(WalletTransactionCard)),
      findsOneWidget,
    );
    expect(
      find.descendant(
          of: sheet,
          matching: find.text(l10n.commonDidNotLoad, findRichText: true)),
      findsOneWidget,
    );
    final before = wallet.refreshCount;
    await tester.tap(find.descendant(
        of: sheet, matching: find.text(l10n.commonRetry, findRichText: true)));
    await tester.pump();
    expect(wallet.refreshCount, before + 1);
    // The editions are read again with it.
    await tester.pump(const Duration(seconds: 30));
  });

  testWidgets('"Connect external wallet" opens the external wallets',
      (tester) async {
    final wallet = _WalletHomeProvider(
      walletAuthority: _readyAuthority(canSign: false),
    );
    final opened = <String?>[];
    await _pumped(() => pumpProductSurface(
          tester,
          child: Builder(
            builder: (context) => Navigator(
              onGenerateRoute: (settings) {
                if (settings.name != '/') opened.add(settings.name);
                return MaterialPageRoute<void>(
                  settings: settings,
                  builder: (_) => settings.name == '/'
                      ? const WalletHome()
                      : const SizedBox(),
                );
              },
            ),
          ),
          size: const Size(390, 2400),
          extraProviders: <SingleChildWidget>[
            ChangeNotifierProvider<WalletProvider>.value(value: wallet),
          ],
        ));
    final l10n = AppLocalizations.of(tester.element(find.byType(WalletHome)))!;
    final link = find.text(l10n.walletSecurityConnectExternalAction);
    await tester.ensureVisible(link);
    await tester.pump();
    await tester.tap(link);
    await tester.pumpAndSettle();
    expect(opened, ['/connect-wallet?step=external']);
  });

  testWidgets('the address of the external wallets opens on that step',
      (tester) async {
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    for (final size in const <Size>[Size(390, 844), Size(1440, 900)]) {
      tester.view.physicalSize = size;
      late BuildContext context;
      await tester.pumpWidget(MaterialApp(
        key: ValueKey(size),
        home: Builder(builder: (inner) {
          context = inner;
          return const SizedBox();
        }),
      ));
      int step(String address) => switch (ActivityNavigation.screenFor(
              context, AppDestination.resolve(address))) {
            final DesktopConnectWalletScreen page => page.initialStep,
            final ConnectWallet page => page.initialStep,
            final other => throw StateError('$other'),
          };
      expect(step('/connect-wallet?step=external'), 3, reason: '$size');
      expect(step('/connect-wallet'), 0, reason: '$size');
      expect(step('/import-wallet'), 1, reason: '$size');
    }
  });
}
