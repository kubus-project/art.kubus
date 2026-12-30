import 'package:art_kubus/l10n/app_localizations.dart';
import 'package:art_kubus/l10n/app_localizations_en.dart';
import 'package:art_kubus/providers/locale_provider.dart';
import 'package:art_kubus/providers/notification_provider.dart';
import 'package:art_kubus/providers/profile_provider.dart';
import 'package:art_kubus/providers/security_gate_provider.dart';
import 'package:art_kubus/providers/themeprovider.dart';
import 'package:art_kubus/providers/wallet_provider.dart';
import 'package:art_kubus/screens/web3/wallet/connectwallet_screen.dart';
import 'package:art_kubus/services/account_cache_store.dart';
import 'package:art_kubus/services/backend_api_service.dart';
import 'package:art_kubus/services/solana_wallet_service.dart';
import 'package:art_kubus/widgets/common/kubus_square_title.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../helpers/secure_storage_absent.dart';
import '../support/account_session_fixture.dart';

const _words = 'abandon abandon abandon abandon abandon abandon abandon '
    'abandon abandon abandon abandon about';
const _wordsWallet = 'wallet-of-the-words-000000000000000001';

/// Records what the page asks of the wallet. [own] is the account's wallet as
/// the server names it: empty for none, null when it cannot be asked.
class _Wallet extends WalletProvider {
  _Wallet(this.own) : super(deferInit: true);

  final String? own;
  final List<String> calls = [];

  @override
  Future<String?> readAccountWallet() async => own;
  @override
  Future<String> deriveWalletAddressFromMnemonic(String mnemonic) async =>
      _wordsWallet;
  @override
  Future<CachedMnemonicDeletionRisk> getCachedMnemonicDeletionRisk({
    String? replacedBy,
  }) async =>
      const CachedMnemonicDeletionRisk(mayBeLost: false);

  @override
  Future<String> importWalletFromMnemonic(
    String mnemonic, {
    DerivedKeyPairResult? preDerived,
    bool markBackedUp = true,
    bool syncBackend = true,
    int? expectedAuthEpoch,
    AccountCacheScope? accountScope,
    bool Function()? sessionStillValid,
  }) async {
    calls.add('import');
    throw StateError('far enough');
  }

  @override
  Future<Map<String, String>> createWallet({bool syncBackend = true}) async {
    calls.add('create');
    throw StateError('far enough');
  }
}

/// With somebody signed in, the wallet page never brings in a wallet that
/// would have to sign in as somebody else.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final l = AppLocalizationsEn();

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    installEmptySecureStorage();
    BackendApiService()
        .setHttpClient(MockClient((_) async => http.Response('{}', 404)));
  });
  tearDown(AccountSessionFixture.end);

  Future<void> press(
    WidgetTester tester,
    _Wallet wallet,
    int step, {
    String words = _words,
    bool submit = true,
    bool embedded = true,
    Size size = const Size(800, 1600),
    Locale locale = const Locale('en'),
  }) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pumpWidget(MultiProvider(
      providers: [
        ChangeNotifierProvider<WalletProvider>.value(value: wallet),
        ChangeNotifierProvider(create: (_) => ProfileProvider()),
        ChangeNotifierProvider(create: (_) => SecurityGateProvider()),
        ChangeNotifierProvider(create: (_) => ThemeProvider()),
        ChangeNotifierProvider(create: (_) => LocaleProvider()),
        ChangeNotifierProvider(create: (_) => NotificationProvider()),
      ],
      child: MaterialApp(
        locale: locale,
        supportedLocales: AppLocalizations.supportedLocales,
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        routes: {
          '/onboarding': (context) => Scaffold(
                body: Text('link step '
                    '${(ModalRoute.of(context)?.settings.arguments as Map?)?['initialStepId']}'),
              ),
        },
        home: Scaffold(
            body: ConnectWallet(initialStep: step, embedded: embedded)),
      ),
    ));
    await tester.pump(const Duration(seconds: 1));
    if (step == 1 && submit) {
      await tester.enterText(find.byType(TextField), words);
    }
    if (!submit) return;
    await tester.tap(find
        .text(step == 1
            ? l.connectWalletImportButton
            : l.connectWalletCreateGenerateButton)
        .last);
    for (var i = 0; i < 5; i++) {
      await tester.pump(const Duration(milliseconds: 200));
    }
  }

  for (final (step, name) in [(1, 'import'), (2, 'create')]) {
    testWidgets("$name leaves another account's session alone", (tester) async {
      AccountSessionFixture.start(accountId: 'account-a');
      final token = BackendApiService().getAuthToken();
      for (final (own, said) in [
        ('another-wallet-000000000000000000001', l.connectWalletSignOutFirst),
        (null, l.commonDidNotLoad),
        ('', 'link step walletConnect'),
      ]) {
        final wallet = _Wallet(own);
        await press(tester, wallet, step);
        expect(wallet.calls, isEmpty);
        expect(find.text(said), findsOneWidget);
        expect(BackendApiService().getAuthToken(), token);
      }
    });

    testWidgets('$name goes on with nobody signed in', (tester) async {
      final wallet = _Wallet(null);
      await press(tester, wallet, step);
      expect(wallet.calls, [name]);
    });
  }

  testWidgets("import brings back the account's own wallet", (tester) async {
    AccountSessionFixture.start(accountId: 'account-a');
    final wallet = _Wallet(_wordsWallet);
    await press(tester, wallet, 1);
    expect(wallet.calls, ['import']);
  });

  testWidgets('on its own page a step scrolls together with the title',
      (tester) async {
    await press(tester, _Wallet(null), 2,
        submit: false, embedded: false, size: const Size(360, 560));
    final title = find.byType(KubusSquareTitle);
    final before = tester.getTopLeft(title).dy;
    // From inside the words of the step, below the title.
    await tester.dragFrom(const Offset(180, 380), const Offset(0, -120));
    await tester.pump(const Duration(seconds: 1));
    expect(tester.getTopLeft(title).dy, lessThan(before - 60));
    expect(tester.takeException(), isNull);
  });

  testWidgets('wallet page accepts 24 words and rejects other counts',
      (tester) async {
    final words24 = List<String>.filled(24, 'word').join('\n');
    final wallet = _Wallet(_wordsWallet);
    await press(tester, wallet, 1, words: words24);
    expect(wallet.calls, ['import']);

    final invalid = _Wallet(_wordsWallet);
    await press(tester, invalid, 1, words: 'one two three');
    expect(invalid.calls, isEmpty);
    expect(
      find.text(l.connectWalletImportInvalidMnemonicWordCountError(3)),
      findsOneWidget,
    );
  });

  for (final locale in const <Locale>[Locale('en'), Locale('sl')]) {
    testWidgets(
        'wallet import describes 12 or 24 words before typing '
        '(${locale.languageCode})', (tester) async {
      await press(
        tester,
        _Wallet(_wordsWallet),
        1,
        submit: false,
        locale: locale,
      );
      final page = tester.element(find.byType(ConnectWallet));
      final l10n = AppLocalizations.of(page)!;
      final expectedDescription = locale.languageCode == 'sl'
          ? 'Vnesi 12- ali 24-besedno obnovitveno frazo, da obnoviš denarnico '
              'z druge naprave in znova povežeš svoj račun.'
          : 'Enter the 12- or 24-word recovery phrase to restore a wallet '
              'from another device and reconnect your account.';
      final expectedHint = locale.languageCode == 'sl'
          ? 'Vnesi 12 ali 24 besed, ločenih s presledki'
          : 'Enter 12 or 24 words separated by spaces';

      expect(l10n.connectWalletImportDescription, expectedDescription);
      expect(l10n.connectWalletImportHint, expectedHint);
      expect(find.text(expectedDescription), findsOneWidget);
      expect(find.text(expectedHint), findsOneWidget);
    });
  }
}
