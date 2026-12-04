import 'dart:async';

import 'package:provider/provider.dart';
import 'package:provider/single_child_widget.dart';

import '../providers/dao_provider.dart';
import '../providers/wallet_provider.dart';
import '../providers/web3provider.dart';
import '../services/public_action_outbox_service.dart';
import '../services/solana_wallet_service.dart';

/// Owns the app-level Web3 provider boundary for the selected build profile.
///
/// The application shell always provides [WalletProvider] separately so it can
/// retain walletless account identity and auth continuation in store builds.
class Web3ProviderComposition {
  const Web3ProviderComposition({required this.enabled});

  final bool enabled;

  List<SingleChildWidget> get foundationProviders => enabled
      ? <SingleChildWidget>[
          Provider<SolanaWalletService>(
            create: (_) => SolanaWalletService(),
          ),
        ]
      : const <SingleChildWidget>[];

  List<SingleChildWidget> get walletDependentProviders => enabled
      ? <SingleChildWidget>[
          ChangeNotifierProxyProvider<WalletProvider, DAOProvider>(
            create: (context) => DAOProvider(
              solanaWalletService: context.read<SolanaWalletService>(),
            ),
            update: (context, walletProvider, daoProvider) {
              final provider = daoProvider ??
                  DAOProvider(
                    solanaWalletService: context.read<SolanaWalletService>(),
                  );
              provider.bindWalletProvider(walletProvider);
              return provider;
            },
          ),
          ListenableProxyProvider2<SolanaWalletService, WalletProvider,
              PublicActionOutboxService>(
            lazy: false,
            create: (_) => PublicActionOutboxService(),
            update: (context, solanaWalletService, walletProvider, outbox) {
              final service = outbox ?? PublicActionOutboxService();
              service.bindSigner(
                walletService: solanaWalletService,
                walletAddressResolver: () =>
                    walletProvider.currentWalletAddress,
              );
              unawaited(service.initialize());
              return service;
            },
          ),
          ChangeNotifierProxyProvider<WalletProvider, Web3Provider>(
            create: (context) => Web3Provider(
              solanaWalletService: context.read<SolanaWalletService>(),
            ),
            update: (context, walletProvider, web3Provider) {
              final provider = web3Provider ??
                  Web3Provider(
                    solanaWalletService: context.read<SolanaWalletService>(),
                  );
              provider.bindWalletProvider(walletProvider);
              return provider;
            },
          ),
        ]
      : <SingleChildWidget>[
          ChangeNotifierProvider<PublicActionOutboxService>(
            lazy: false,
            create: (_) {
              final service = PublicActionOutboxService();
              unawaited(service.initialize());
              return service;
            },
          ),
        ];
}
