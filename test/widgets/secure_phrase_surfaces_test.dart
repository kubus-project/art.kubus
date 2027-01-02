import 'dart:async';
import 'dart:io';

import 'package:art_kubus/l10n/app_localizations.dart';
import 'package:art_kubus/providers/chat_provider.dart';
import 'package:art_kubus/providers/locale_provider.dart';
import 'package:art_kubus/providers/notification_provider.dart';
import 'package:art_kubus/providers/profile_provider.dart';
import 'package:art_kubus/providers/security_gate_provider.dart';
import 'package:art_kubus/providers/themeprovider.dart';
import 'package:art_kubus/providers/wallet_provider.dart';
import 'package:art_kubus/screens/web3/wallet/connectwallet_screen.dart';
import 'package:art_kubus/screens/web3/wallet/mnemonic_reveal_screen.dart';
import 'package:art_kubus/widgets/onboarding/onboarding_wallet_connect_step.dart';
import 'package:art_kubus/widgets/wallet_backup_prompts.dart';
import 'package:art_kubus/widgets/wallet_mnemonic_backup_prompt.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../helpers/secure_storage_absent.dart';

const _channel = MethodChannel('art.kubus/secure_screen');
const _words = 'abandon abandon abandon abandon abandon abandon abandon '
    'abandon abandon abandon abandon about';

class _Wallet extends WalletProvider {
  _Wallet() : super(deferInit: true);

  @override
  Future<String?> readCachedMnemonic() async => _words;
}

class _Gate extends SecurityGateProvider {
  @override
  Future<bool> requireSensitiveActionVerification() async => true;
}

typedef _Opener = Future<void> Function(WidgetTester, BuildContext);

/// Every place that shows or takes a recovery phrase, by the file it is in.
final Map<String, List<(String, Size, Widget?, _Opener?)>> _surfaces = {
  'screens/web3/wallet/mnemonic_reveal_screen.dart': [
    ('reveal page', const Size(390, 844), const MnemonicRevealScreen(), null),
  ],
  'screens/web3/wallet/connectwallet_screen.dart': [
    (
      'import on the wallet page',
      const Size(390, 844),
      const ConnectWallet(initialStep: 1),
      null
    ),
    (
      'import inside sign-in',
      const Size(390, 844),
      const ConnectWallet(initialStep: 1, embedded: true, authInline: true),
      null
    ),
  ],
  'widgets/onboarding/onboarding_wallet_connect_step.dart': [
    (
      'import in the link step',
      const Size(390, 844),
      OnboardingWalletConnectStep(onWalletLinked: (_) async => true),
      (tester, context) => tester.tap(find
          .text(AppLocalizations.of(context)!.walletSetupAlreadyHaveWallet)),
    ),
  ],
  'widgets/wallet_backup_prompts.dart': [
    (
      'import while restoring',
      const Size(390, 844),
      null,
      (tester, context) async =>
          unawaited(showWalletRecoveryPhraseImportPrompt(context: context)),
    ),
  ],
  'widgets/wallet_mnemonic_backup_prompt.dart': [
    for (final (name, size) in const [
      ('new phrase on a phone', Size(390, 844)),
      ('new phrase on a desktop', Size(1440, 900)),
    ])
      (
        name,
        size,
        null,
        (tester, context) async => unawaited(showWalletMnemonicBackupPrompt(
              context: context,
              mnemonic: _words,
              address: 'made-up-wallet',
            )),
      ),
  ],
};

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late List<bool> held;

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    installEmptySecureStorage();
    held = [];
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(_channel, (call) async {
      expect(call.method, 'setSecure');
      held.add(call.arguments as bool);
      return null;
    });
  });
  tearDown(() => TestDefaultBinaryMessengerBinding
      .instance.defaultBinaryMessenger
      .setMockMethodCallHandler(_channel, null));

  for (final (name, size, page, open) in _surfaces.values.expand((s) => s)) {
    testWidgets('no picture is taken of a phrase: $name', (tester) async {
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      late BuildContext host;
      await tester.pumpWidget(MultiProvider(
        providers: [
          ChangeNotifierProvider<WalletProvider>(create: (_) => _Wallet()),
          ChangeNotifierProvider<SecurityGateProvider>(create: (_) => _Gate()),
          ChangeNotifierProvider(create: (_) => ProfileProvider()),
          ChangeNotifierProvider(create: (_) => ChatProvider()),
          ChangeNotifierProvider(create: (_) => ThemeProvider()),
          ChangeNotifierProvider(create: (_) => LocaleProvider()),
          ChangeNotifierProvider(create: (_) => NotificationProvider()),
        ],
        child: MaterialApp(
          supportedLocales: AppLocalizations.supportedLocales,
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          home: Scaffold(
            body: Builder(builder: (context) {
              host = context;
              return page ?? const SizedBox.shrink();
            }),
          ),
        ),
      ));
      await tester.pump();
      if (open != null) {
        expect(held, isEmpty);
        await open(tester, host);
      }
      await tester.pump(const Duration(milliseconds: 500));
      await tester.pump();
      expect(held, [true]);

      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump(const Duration(seconds: 1));
      expect(held, [true, false]);
    });
  }

  test('the list above names every file with a phrase in it', () {
    final marks = RegExp('connectWalletImportHint|walletRecoveryPhraseLabel|'
        'walletSetupRecoveryPhraseLabel|mnemonic_phrase_box|'
        'mnemonicRevealShowButton');
    final found = {
      for (final folder in ['screens', 'widgets'])
        for (final file in Directory('lib/$folder')
            .listSync(recursive: true)
            .whereType<File>())
          if (file.path.endsWith('.dart') &&
              marks.hasMatch(file.readAsStringSync()))
            file.path.replaceAll(r'\', '/').substring('lib/'.length),
    };
    expect(found, _surfaces.keys.toSet());
  });
}
