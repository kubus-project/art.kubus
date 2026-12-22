import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// Release builds must not expose developer controls through Settings.
///
/// Widget tests always run in debug mode, so `kDebugMode` cannot be flipped
/// here. Instead this guard checks that Settings delegates its developer rows
/// to one widget with an unconditional compile-time release guard.
void main() {
  test('Settings has no role simulation and isolates developer rows', () {
    final libSources = Directory('lib')
        .listSync(recursive: true)
        .whereType<File>()
        .where((file) => file.path.endsWith('.dart'))
        .where((file) => !file.path.replaceAll('\\', '/').contains('/l10n/'))
        .map((file) => file.readAsStringSync())
        .join('\n');
    expect(libSources, isNot(contains('setRoleFlags')));
    expect(libSources, isNot(contains('settingsRoleSimulation')));

    final settings =
        File('lib/screens/settings_screen_parts/settings_screen_p1.dart')
            .readAsStringSync();
    expect(settings, contains('const SettingsDeveloperSection()'));
    expect(settings, isNot(contains('PlatformDebugWidget')));
    expect(settings, isNot(contains('MapPerformanceDebug')));

    final developerWidget =
        File('lib/widgets/debug/settings_developer_section.dart')
            .readAsStringSync();
    expect(
      developerWidget,
      contains('if (!kDebugMode) return const SizedBox.shrink();'),
    );
    expect(developerWidget, contains('PlatformDebugWidget'));
    expect(developerWidget, contains('MapPerformanceDebug'));
  });

  test('external signer has no direct sign-and-send API', () {
    final signer = File('lib/services/external_wallet_signer_service.dart')
        .readAsStringSync()
        .replaceAll('\r\n', '\n');
    final browserInterface =
        File('lib/services/browser_solana_wallet_service.dart')
            .readAsStringSync();
    final browserStub =
        File('lib/services/browser_solana_wallet_service_stub.dart')
            .readAsStringSync();
    final browserWeb =
        File('lib/services/browser_solana_wallet_service_web.dart')
            .readAsStringSync();
    final provider =
        File('lib/providers/wallet_provider.dart').readAsStringSync();

    expect(signer, isNot(contains('signAndSendTransactionBase64')));
    expect(browserInterface, isNot(contains('signAndSendTransactionBase64')));
    expect(browserStub, isNot(contains('signAndSendTransactionBase64')));
    expect(browserWeb, isNot(contains('signAndSendTransactionBase64')));
    expect(provider,
        isNot(contains('Future<String> signAndSendTransactionBase64')));
  });

  test('external signer test seams are inert in release', () {
    final signer = File('lib/services/external_wallet_signer_service.dart')
        .readAsStringSync()
        .replaceAll('\r\n', '\n');
    for (final name in <String>[
      'replaceBrowserWalletService',
      'replaceModalConnectorForTesting',
      'resetModalConnectorForTesting',
      'setBrowserWalletSessionForTesting',
      'resetBrowserWalletService',
    ]) {
      final start = signer.indexOf('void $name(');
      expect(start, isNonNegative, reason: '$name remains the test seam');
      final end = signer.indexOf('\n  }\n', start);
      expect(end, isNonNegative, reason: '$name has a complete body');
      final body = signer.substring(start, end);
      final bodyStart = body.indexOf(') {') + 3;
      expect(
        body.substring(bodyStart).trimLeft(),
        startsWith('assert(() {'),
        reason: '$name has no release side effects outside assert',
      );
      expect(body, contains('assert(() {'),
          reason: '$name is inert in release');
      expect(body, contains('return true;'), reason: '$name is assert-only');
      expect(
        body.trimRight().endsWith('}());'),
        isTrue,
        reason: '$name closes the assert guard at the method boundary',
      );
    }
  });

  test('Reown transaction routing resolves approved Devnet explicitly', () {
    final chainState = File('lib/services/external_wallet_chain_state.dart')
        .readAsStringSync();
    final connector = File('lib/services/external_wallet_reown_connector.dart')
        .readAsStringSync()
        .replaceAll('\r\n', '\n');
    final signer = File('lib/services/external_wallet_signer_service.dart')
        .readAsStringSync();

    expect(
      chainState,
      contains(
          'ExternalWalletTransactionChainState reownTransactionChainState('),
    );
    final transactionStateStart = connector.indexOf(
      'ExternalWalletTransactionChainState transactionChainState()',
    );
    final transactionStateEnd =
        connector.indexOf('\n  }\n', transactionStateStart);
    expect(transactionStateStart, isNonNegative);
    expect(transactionStateEnd, isNonNegative);
    final transactionState =
        connector.substring(transactionStateStart, transactionStateEnd);
    expect(
      transactionState,
      contains(
          'reownTransactionChainState(_approvedSolanaTransactionChainIds())'),
    );

    final requestStart = connector.indexOf('Future<dynamic> requestSolana(');
    final requestEnd = connector.indexOf('\n  }\n', requestStart);
    expect(requestStart, isNonNegative);
    expect(requestEnd, isNonNegative);
    final requestBody = connector.substring(requestStart, requestEnd);
    expect(requestBody, contains('_approvedSolanaTransactionChainIds()'));
    expect(requestBody, contains('chainId: requestChainId'));
    expect(connector, contains('session.sessionService.isMagic'));
    expect(
      connector,
      contains('modal.getApprovedChains(namespace: _solanaNamespace)'),
    );
    expect(signer, contains('chainId: _solanaChainId()'));
  });
}
