// Stub implementation tests must exercise the independent store package
// while the root development profile still selects the real implementation.
// ignore_for_file: avoid_relative_lib_imports

import 'package:art_kubus/config/config.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import '../../packages/kubus_web3_runtime_stub/lib/bip39.dart' as bip39;
import '../../packages/kubus_web3_runtime_stub/lib/encoder.dart' as encoder;
import '../../packages/kubus_web3_runtime_stub/lib/qr_flutter.dart' as qr;
import '../../packages/kubus_web3_runtime_stub/lib/reown_appkit.dart' as reown;
import '../../packages/kubus_web3_runtime_stub/lib/solana.dart' as solana;
import '../../packages/kubus_web3_runtime_stub/lib/web3_unavailable_error.dart';

void main() {
  setUpAll(() {
    if (AppConfig.web3Enabled) {
      fail(
        'Store-profile tests require --dart-define=KUBUS_WEB3_ENABLED=false.',
      );
    }
  });

  test('mnemonic generation fails closed and validation returns false', () {
    expect(
      () => bip39.generateMnemonic(),
      throwsA(
        isA<Web3UnavailableError>().having(
          (error) => error.memberName,
          'memberName',
          'generateMnemonic',
        ),
      ),
    );
    expect(bip39.validateMnemonic('any phrase'), isFalse);
  });

  test('key derivation and RPC operations throw the typed unavailable error',
      () async {
    await expectLater(
      solana.Ed25519HDKeyPair.fromMnemonic('phrase'),
      throwsA(
        isA<Web3UnavailableError>().having(
          (error) => error.memberName,
          'memberName',
          'Ed25519HDKeyPair.fromMnemonic',
        ),
      ),
    );
    expect(
      () => solana.RpcClient('https://rpc.invalid'),
      throwsA(isA<Web3UnavailableError>()),
    );
  });

  test('transaction encoding and signing throw the typed unavailable error',
      () {
    expect(
      () => encoder.SignedTx().encode(),
      throwsA(
        isA<Web3UnavailableError>().having(
          (error) => error.memberName,
          'memberName',
          'SignedTx.encode',
        ),
      ),
    );
    expect(
      () => encoder.ByteArray.u8(1),
      throwsA(isA<Web3UnavailableError>()),
    );
  });

  testWidgets('QR rendering and wallet modal operations fail typed',
      (tester) async {
    BuildContext? rootContext;
    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) {
            rootContext = context;
            return const SizedBox.shrink();
          },
        ),
      ),
    );
    final context = rootContext!;
    expect(
      () => const qr.QrImageView(data: 'wallet').build(context),
      throwsA(
        isA<Web3UnavailableError>().having(
          (error) => error.memberName,
          'memberName',
          'QrImageView.build',
        ),
      ),
    );
    final modal = reown.ReownAppKitModal(
      context: context,
      projectId: 'unused',
      metadata: const reown.PairingMetadata(
        name: 'art.kubus',
        description: '',
        url: '',
        icons: <String>[],
        redirect: reown.Redirect(native: '', universal: ''),
      ),
      optionalNamespaces: const <String, reown.RequiredNamespace>{},
      logLevel: reown.LogLevel.error,
      enableAnalytics: false,
    );
    await expectLater(
      modal.openModalView(),
      throwsA(
        isA<Web3UnavailableError>().having(
          (error) => error.memberName,
          'memberName',
          'ReownAppKitModal.openModalView',
        ),
      ),
    );
  });
}
