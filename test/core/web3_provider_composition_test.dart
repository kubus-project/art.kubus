import 'package:art_kubus/config/config.dart';
import 'package:art_kubus/core/web3_provider_composition.dart';
import 'package:art_kubus/providers/dao_provider.dart';
import 'package:art_kubus/providers/wallet_provider.dart';
import 'package:art_kubus/providers/web3provider.dart';
import 'package:art_kubus/services/public_action_outbox_service.dart';
import 'package:art_kubus/services/solana_wallet_service.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:provider/single_child_widget.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
  });

  testWidgets(
    'default composition provides the Web3 services and outbox',
    (tester) async {
      if (!AppConfig.web3Enabled) {
        markTestSkipped(
          'This composition test requires the default Web3 profile.',
        );
        return;
      }

      final composition = Web3ProviderComposition(
        enabled: AppConfig.web3Enabled,
      );
      late BuildContext context;
      await tester.pumpWidget(
        MultiProvider(
          providers: <SingleChildWidget>[
            ...composition.foundationProviders,
            ChangeNotifierProvider<WalletProvider>(
              create: (providerContext) => WalletProvider(
                solanaWalletService:
                    providerContext.read<SolanaWalletService>(),
                deferInit: true,
              ),
            ),
            ...composition.walletDependentProviders,
          ],
          child: MaterialApp(
            home: Builder(
              builder: (builderContext) {
                context = builderContext;
                return const Scaffold(body: Text('Web3 composition ready'));
              },
            ),
          ),
        ),
      );
      await tester.pump();

      expect(find.text('Web3 composition ready'), findsOneWidget);
      expect(context.read<SolanaWalletService>(), isA<SolanaWalletService>());
      expect(context.read<WalletProvider>().walletOperationsAvailable, isTrue);
      expect(context.read<DAOProvider>(), isA<DAOProvider>());
      expect(
        context.read<PublicActionOutboxService>(),
        isA<PublicActionOutboxService>(),
      );
      expect(context.read<Web3Provider>(), isA<Web3Provider>());

      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump();
    },
  );
}
