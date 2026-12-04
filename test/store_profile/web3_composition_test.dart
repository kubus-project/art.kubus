import 'package:art_kubus/config/config.dart';
import 'package:art_kubus/core/web3_provider_composition.dart';
import 'package:art_kubus/providers/dao_provider.dart';
import 'package:art_kubus/providers/wallet_provider.dart';
import 'package:art_kubus/providers/web3provider.dart';
import 'package:art_kubus/services/external_wallet_reown_connector.dart';
import 'package:art_kubus/services/external_wallet_signer_service.dart';
import 'package:art_kubus/services/public_action_outbox_service.dart';
import 'package:art_kubus/services/solana_wallet_service.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:provider/single_child_widget.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUpAll(() {
    if (AppConfig.web3Enabled) {
      fail(
        'Store-profile tests require --dart-define=KUBUS_WEB3_ENABLED=false.',
      );
    }
  });

  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    SolanaWalletService.debugConstructionCount = 0;
    DAOProvider.debugConstructionCount = 0;
    Web3Provider.debugConstructionCount = 0;
    ReownConnectorConstructionProbe.debugConstructionCount = 0;
    ExternalWalletSignerService.debugConstructionCount = 0;
  });

  testWidgets(
      'store composition builds without Web3 services or signer binding',
      (tester) async {
    final composition = Web3ProviderComposition(enabled: AppConfig.web3Enabled);
    late WalletProvider walletProvider;
    late BuildContext storeContext;
    await tester.pumpWidget(
      MultiProvider(
        providers: <SingleChildWidget>[
          ...composition.foundationProviders,
          ChangeNotifierProvider<WalletProvider>(
            create: (_) => WalletProvider(deferInit: true),
          ),
          ...composition.walletDependentProviders,
        ],
        child: MaterialApp(
          home: Builder(
            builder: (context) {
              storeContext = context;
              final wallet = context.read<WalletProvider>();
              walletProvider = wallet;
              expect(wallet.walletOperationsAvailable, isFalse);
              expect(context.read<SolanaWalletService?>(), isNull);
              expect(context.read<DAOProvider?>(), isNull);
              expect(context.read<Web3Provider?>(), isNull);
              expect(
                context
                    .read<PublicActionOutboxService>()
                    .hasSignerBindingForTesting,
                isFalse,
              );
              return const Scaffold(body: Text('store composition ready'));
            },
          ),
        ),
      ),
    );
    await tester.pump();

    expect(find.text('store composition ready'), findsOneWidget);
    expect(SolanaWalletService.debugConstructionCount, 0);
    expect(DAOProvider.debugConstructionCount, 0);
    expect(Web3Provider.debugConstructionCount, 0);
    expect(ReownConnectorConstructionProbe.debugConstructionCount, 0);
    expect(ExternalWalletSignerService.debugConstructionCount, 0);

    expect(await walletProvider.signMessage('no-op'), isEmpty);
    expect(await walletProvider.createWallet(), isEmpty);
    expect(await walletProvider.signTransactionBase64('no-op'), isEmpty);
    expect(
      await walletProvider.createEncryptedWalletBackup(
        recoveryPassword: 'unused',
      ),
      isNull,
    );
    expect(
      await walletProvider.verifyEncryptedWalletBackup(
        recoveryPassword: 'unused',
      ),
      isNull,
    );
    expect(
      await walletProvider.previewSwapQuote(
        fromToken: 'SOL',
        toToken: 'KUB8',
        amount: 1,
      ),
      isNull,
    );
    expect(
      await walletProvider.swapTokens(
        fromToken: 'SOL',
        toToken: 'KUB8',
        fromAmount: 1,
        toAmount: 1,
      ),
      isNull,
    );
    expect(
      await walletProvider.sendSplTokenPaymentRaw(
        mintAddress: 'unused',
        toAddress: 'unused',
        rawAmount: BigInt.one,
        decimals: 0,
      ),
      isNull,
    );
    expect(
      await walletProvider.sendTransaction(
        token: 'SOL',
        amount: 1,
        toAddress: 'unavailable',
      ),
      isNull,
    );
    expect(
      await walletProvider.connectExternalWallet(storeContext),
      isNull,
    );
    expect(walletProvider.lastError, contains('unavailable'));
    expect(ExternalWalletSignerService.debugConstructionCount, 0);
  });
}
