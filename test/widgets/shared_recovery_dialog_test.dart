import 'dart:async';
import 'dart:io';

import 'package:art_kubus/config/config.dart';
import 'package:art_kubus/l10n/app_localizations.dart';
import 'package:art_kubus/l10n/app_localizations_en.dart';
import 'package:art_kubus/l10n/app_localizations_sl.dart';
import 'package:art_kubus/models/user_profile.dart';
import 'package:art_kubus/providers/profile_provider.dart';
import 'package:art_kubus/providers/security_gate_provider.dart';
import 'package:art_kubus/providers/wallet_provider.dart';
import 'package:art_kubus/services/account_cache_store.dart';
import 'package:art_kubus/services/backend_api_service.dart';
import 'package:art_kubus/services/encrypted_wallet_backup_service.dart';
import 'package:art_kubus/services/solana_wallet_service.dart';
import 'package:art_kubus/services/wallet_recovery_flow_service.dart';
import 'package:art_kubus/utils/kubus_color_roles.dart';
import 'package:art_kubus/utils/kubus_family_tokens.dart';
import 'package:art_kubus/utils/wallet_utils.dart';
import 'package:art_kubus/widgets/glass_components.dart';
import 'package:art_kubus/widgets/wallet_backup_prompts.dart';
import 'package:art_kubus/widgets/wallet_mnemonic_backup_prompt.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../support/product_surface_harness.dart';

/// Shared page checks for disabled buttons, recovery flow and secret fields.
const _dummyWords = 'a b c d e f g h i j k l';

class _Profile extends ProfileProvider {
  _Profile({this.loading = false, String? account}) {
    _user = account == null ? null : _profileOf(account);
  }

  UserProfile? _user;
  bool loading;

  static UserProfile _profileOf(String account) => UserProfile(
        id: account,
        userId: account,
        walletAddress: 'wallet-$account',
        username: account,
        displayName: account,
        bio: '',
        avatar: '',
        createdAt: DateTime(2026),
        updatedAt: DateTime(2026),
      );

  @override
  UserProfile? get currentUser => _user;

  @override
  bool get isAccountProfileHydrationPending => loading;

  void become(String? account) {
    loading = false;
    _user = account == null ? null : _profileOf(account);
    notifyListeners();
  }
}

class _Wallet extends WalletProvider {
  _Wallet(this.passkeyError,
      {this.passkeyAnswer,
      this.passwordAnswer,
      List<bool> passwordResults = const <bool>[],
      this.managedAnswer,
      this.phraseAnswer,
      this.phraseAddress = 'wallet-other'})
      : passwordResults = List<bool>.of(passwordResults),
        super(deferInit: true);

  final String? passkeyError;
  final Completer<bool>? passkeyAnswer;
  final Completer<bool>? passwordAnswer;
  final List<bool> passwordResults;
  final Completer<ManagedWalletReconnectOutcome>? managedAnswer;
  final Completer<bool>? phraseAnswer;
  final String phraseAddress;
  String? address = 'wallet-x';
  bool signer = false;
  int restores = 0;
  int passkeyAttempts = 0;
  int imports = 0;
  int readOnly = 0;

  @override
  String? get currentWalletAddress => address;

  @override
  bool get hasSigner => signer;

  @override
  Future<void> setReadOnlyWalletIdentity(
    String address, {
    bool persist = true,
    bool loadData = true,
    bool syncBackend = false,
    int? expectedAuthEpoch,
    String? expectedAccountKey,
    AccountCacheScope? accountScope,
    bool Function()? sessionStillValid,
  }) async {
    readOnly += 1;
  }

  @override
  Future<ManagedWalletReconnectOutcome> recoverManagedWalletSession({
    String? walletAddress,
    bool refreshBackendSession = true,
    int? expectedAuthEpoch,
    AccountCacheScope? accountScope,
    bool Function()? sessionStillValid,
  }) async {
    final answer = managedAnswer;
    if (answer == null) {
      return ManagedWalletReconnectOutcome.manualConnectRequired;
    }
    final outcome = await answer.future;
    if (_ended(expectedAuthEpoch, sessionStillValid)) {
      return ManagedWalletReconnectOutcome.failed;
    }
    if (outcome == ManagedWalletReconnectOutcome.signerRestored) {
      address = walletAddress;
      signer = true;
    }
    return outcome;
  }

  @override
  Future<EncryptedWalletBackupDefinition?> getEncryptedWalletBackup({
    String? walletAddress,
    bool refresh = false,
  }) async =>
      EncryptedWalletBackupDefinition(
        walletAddress: 'wallet-x',
        version: 1,
        kdfName: 'argon2id',
        kdfParams: const <String, dynamic>{},
        salt: 'salt',
        wrappedDekNonce: 'n',
        wrappedDekCiphertext: 'c',
        mnemonicNonce: 'n',
        mnemonicCiphertext: 'c',
        passkeys: <WalletBackupPasskeyDefinition>[
          if (passkeyError != null || passkeyAnswer != null)
            const WalletBackupPasskeyDefinition(
                credentialId: 'credential', transports: <String>['internal']),
        ],
      );

  @override
  Future<bool> restoreSignerFromEncryptedWalletBackupPasskey({
    String? walletAddress,
    int? expectedAuthEpoch,
    AccountCacheScope? accountScope,
    bool Function()? sessionStillValid,
  }) async {
    passkeyAttempts += 1;
    final answer = passkeyAnswer;
    if (answer == null) {
      throw EncryptedWalletBackupException(passkeyError!);
    }
    final restored = await answer.future;
    if (_ended(expectedAuthEpoch, sessionStillValid)) {
      return false;
    }
    if (restored) {
      address = walletAddress;
      signer = true;
    }
    return restored;
  }

  @override
  Future<bool> restoreSignerFromEncryptedWalletBackup({
    required String recoveryPassword,
    String? walletAddress,
    int? expectedAuthEpoch,
    AccountCacheScope? accountScope,
    bool Function()? sessionStillValid,
  }) async {
    restores += 1;
    final answer = passwordAnswer;
    final restored = answer == null
        ? (passwordResults.isEmpty ? false : passwordResults.removeAt(0))
        : await answer.future;
    if (_ended(expectedAuthEpoch, sessionStillValid)) {
      return false;
    }
    if (restored) {
      address = walletAddress;
      signer = true;
    }
    return restored;
  }

  /// Nothing is stored on this device: the real read would ask the platform's
  /// storage, which never answers in a test.
  @override
  Future<CachedMnemonicDeletionRisk> getCachedMnemonicDeletionRisk({
    String? replacedBy,
  }) async =>
      const CachedMnemonicDeletionRisk(mayBeLost: false);

  @override
  Future<String> deriveWalletAddressFromMnemonic(String mnemonic) async =>
      phraseAddress;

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
    imports += 1;
    final answer = phraseAnswer;
    if (answer == null) return '';
    final restored = await answer.future;
    if (!restored || _ended(expectedAuthEpoch, sessionStillValid)) {
      return '';
    }
    address = 'wallet-x';
    signer = true;
    return 'wallet-x';
  }
}

/// As the wallet asks it: the caller's own check, or the session it named.
bool _ended(int? expectedAuthEpoch, bool Function()? sessionStillValid) =>
    !(sessionStillValid?.call() ?? true) ||
    (expectedAuthEpoch != null &&
        expectedAuthEpoch != BackendApiService().authSessionEpoch);

class _Gate extends SecurityGateProvider {
  Completer<bool> answer = Completer<bool>()..complete(true);

  @override
  Future<bool> requireSensitiveActionVerification() => answer.future;
}

typedef _Run = ({
  _Profile profile,
  _Wallet wallet,
  _Gate gate,
  List<WalletRecoveryResult> results,
});

Future<_Run> _recover(
  WidgetTester tester, {
  _Profile? profile,
  String? passkeyError,
  Completer<bool>? passkeyAnswer,
  Completer<bool>? passwordAnswer,
  List<bool> passwordResults = const <bool>[],
  Completer<ManagedWalletReconnectOutcome>? managedAnswer,
  Completer<bool>? phraseAnswer,
  String phraseAddress = 'wallet-other',
  Future<bool> Function()? passkeySupportCheckForTesting,
}) async {
  BackendApiService().refreshAuthSessionForTesting('session-x');
  final run = (
    profile: profile ?? _Profile(account: 'x'),
    wallet: _Wallet(passkeyError,
        passkeyAnswer: passkeyAnswer,
        passwordAnswer: passwordAnswer,
        passwordResults: passwordResults,
        managedAnswer: managedAnswer,
        phraseAnswer: phraseAnswer,
        phraseAddress: phraseAddress),
    gate: _Gate(),
    results: <WalletRecoveryResult>[],
  );
  addTearDown(run.profile.dispose);
  await tester.pumpWidget(ChangeNotifierProvider<ProfileProvider>.value(
    value: run.profile,
    child: MaterialApp(
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      home: Builder(
        builder: (context) => Scaffold(
          body: TextButton(
            onPressed: () async => run.results.add(
                await const WalletRecoveryFlowService()
                    .recoverSignerForAccountWallet(
              context: context,
              walletAddress: 'wallet-x',
              walletProvider: run.wallet,
              securityGateProvider: run.gate,
              origin: WalletRecoveryOrigin.postAuth,
              passkeySupportCheckForTesting: passkeySupportCheckForTesting,
            )),
            child: const Text('recover'),
          ),
        ),
      ),
    ),
  ));
  await tester.tap(find.text('recover'));
  await _settle(tester);
  return run;
}

Future<void> _settle(WidgetTester tester) async {
  for (var i = 0; i < 12; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
}

Future<void> _tap(WidgetTester tester, String text) async {
  // A choice can be below the fold of the test window.
  await tester.ensureVisible(find.text(text));
  await tester.pump();
  await tester.tap(find.text(text));
  await _settle(tester);
}

Future<void> _submitPassword(WidgetTester tester) async {
  await tester.enterText(find.byType(TextFormField), 'long-enough');
  await tester.tap(find.byType(FilledButton));
  await _settle(tester);
}

const _usePassword = 'Use recovery password';
const _usePasskey = 'Use a passkey';
const _importPhrase = 'Import recovery phrase';
const _fallbackText =
    'Choose another way to restore wallet signing on this device.';
const _passkeyText = 'Passkey recovery is unavailable on this device. Use the '
    'recovery password or recovery phrase to restore wallet access.';

Future<BuildContext> _page(WidgetTester tester,
    {Brightness brightness = Brightness.light}) async {
  late BuildContext page;
  final prior = FlutterError.onError;
  await pumpProductSurface(tester,
      size: const Size(390, 844),
      brightness: brightness,
      locale: const Locale('en'), child: Builder(builder: (context) {
    page = context;
    return const Scaffold();
  }));
  FlutterError.onError = prior;
  return page;
}

Material _material(WidgetTester tester, String label) =>
    tester.widget<Material>(find
        .ancestor(of: find.text(label), matching: find.byType(Material))
        .first);

TextStyle _drawn(WidgetTester tester, String text) => tester
    .renderObject<RenderParagraph>(find
        .descendant(of: find.text(text), matching: find.byType(RichText))
        .first)
    .text
    .style!;

void _secretField(TextField field) {
  expect(field.autocorrect, isFalse, reason: 'autocorrect');
  expect(field.enableSuggestions, isFalse, reason: 'suggestions');
  expect(field.enableIMEPersonalizedLearning, isFalse, reason: 'learning');
}

void main() {
  test('both import hints name 12 and 24 words', () {
    expect(AppLocalizationsEn().connectWalletImportHint,
        'Enter 12 or 24 words separated by spaces');
    expect(AppLocalizationsSl().connectWalletImportHint,
        'Vnesi 12 ali 24 besed, ločenih s presledki');
  });

  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
  });

  for (final brightness in Brightness.values) {
    testWidgets('disabled dialog buttons, ${brightness.name}', (tester) async {
      final page = await _page(tester, brightness: brightness);
      final colors = KubusFamilyColors.of(page);
      final roles = KubusColorRoles.of(page);
      final onOffset =
          brightness == Brightness.dark ? colors.ink : colors.secondary;
      unawaited(showKubusDialog<void>(
        context: page,
        builder: (context) => KubusAlertDialog(
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const FilledButton(onPressed: null, child: Text('in filled')),
              const OutlinedButton(onPressed: null, child: Text('in outline')),
              FilledButton(
                  style: kubusDestructiveStyle(context),
                  onPressed: null,
                  child: const Text('in delete')),
              FilledButton(
                  style: kubusDestructiveStyle(context),
                  onPressed: () {},
                  child: const Text('delete enabled')),
            ],
          ),
          actions: const [
            OutlinedButton(onPressed: null, child: Text('outline')),
            FilledButton(onPressed: null, child: Text('filled')),
            ElevatedButton(onPressed: null, child: Text('raised')),
          ],
        ),
      ));
      await _settle(tester);
      for (final label in ['in filled', 'in delete', 'filled', 'raised']) {
        expect(_material(tester, label).color, colors.offset, reason: label);
        expect(_drawn(tester, label).color, onOffset, reason: label);
      }
      expect(_material(tester, 'delete enabled').color, roles.destructive);
      expect(_drawn(tester, 'delete enabled').color, roles.onDestructive);
      for (final label in ['in outline', 'outline']) {
        final shape = _material(tester, label).shape! as OutlinedBorder;
        expect(shape.side.color, colors.secondary, reason: label);
        expect(_drawn(tester, label).color, colors.secondary, reason: label);
      }
    });

    testWidgets('unconfirmed phrase button, ${brightness.name}',
        (tester) async {
      final page = await _page(tester, brightness: brightness);
      final colors = KubusFamilyColors.of(page);
      unawaited(showWalletMnemonicBackupPrompt(
          context: page, mnemonic: _dummyWords, address: 'sample'));
      await _settle(tester);
      final label =
          AppLocalizations.of(page)!.connectWalletMnemonicDialogConfirmButton;
      expect(_material(tester, label).color, colors.offset);
      expect(_drawn(tester, label).color,
          brightness == Brightness.dark ? colors.ink : colors.secondary);
      _secretField(tester.widget<TextField>(find.byType(TextField)));
    });
  }

  testWidgets('mnemonic backup prompt uses the shared short address format',
      (tester) async {
    final page = await _page(tester);
    const address = 'LongWalletAddress12345678901234567890';
    unawaited(showWalletMnemonicBackupPrompt(
      context: page,
      mnemonic: _dummyWords,
      address: address,
    ));
    await _settle(tester);

    final l10n = AppLocalizations.of(page)!;
    expect(
      find.text(l10n.connectWalletMnemonicDialogAddressLabel(
        WalletUtils.shortAddress(address),
      )),
      findsOneWidget,
    );
  });

  testWidgets('a dialog text action is underlined only when it can be used',
      (tester) async {
    final page = await _page(tester);
    unawaited(showKubusDialog<void>(
      context: page,
      builder: (context) => KubusAlertDialog(
        actions: [
          const TextButton(onPressed: null, child: Text('off')),
          TextButton(onPressed: () {}, child: const Text('on')),
          FilledButton(onPressed: () {}, child: const Text('go')),
        ],
      ),
    ));
    await _settle(tester);
    expect(_drawn(tester, 'on').decoration, TextDecoration.underline);
    expect(
        _drawn(tester, 'off').decoration, anyOf(isNull, TextDecoration.none));
    expect(_drawn(tester, 'go').decoration, anyOf(isNull, TextDecoration.none));
  });

  testWidgets('the imported phrase field keeps the keyboard from learning',
      (tester) async {
    final page = await _page(tester);
    unawaited(showWalletRecoveryPhraseImportPrompt(context: page));
    await _settle(tester);
    _secretField(tester.widget<TextField>(find.byType(TextField)));
  });

  testWidgets('recovery phrase submit clears the controller before exit',
      (tester) async {
    final page = await _page(tester);
    final prompt = showWalletRecoveryPhraseImportPrompt(context: page);
    await _settle(tester);
    final field = find.byType(TextFormField);
    final controller = tester.widget<TextFormField>(field).controller!;
    await tester.enterText(field, _dummyWords);
    await tester.tap(find.byType(FilledButton));
    await tester.pump();
    expect(controller.text, isEmpty);
    expect(find.text('Recovery phrase must contain 12 or 24 words.'),
        findsNothing);
    expect(await prompt, _dummyWords);
    await _settle(tester);
  });

  testWidgets('accepts a multiline 24 word recovery phrase', (tester) async {
    final page = await _page(tester);
    final prompt = showWalletRecoveryPhraseImportPrompt(context: page);
    await _settle(tester);
    final l10n = AppLocalizations.of(page)!;
    expect(find.text(l10n.connectWalletImportHint), findsOneWidget);
    final field = find.byType(TextFormField);
    final entered = List<String>.filled(24, 'word').join('\n');
    final normalized = List<String>.filled(24, 'word').join(' ');

    await tester.enterText(field, entered);
    await tester.tap(find.byType(FilledButton));
    await tester.pump();

    expect(await prompt, normalized);
    await _settle(tester);
  });

  testWidgets('recovery phrase cancel clears text and its error before exit',
      (tester) async {
    final page = await _page(tester);
    final prompt = showWalletRecoveryPhraseImportPrompt(context: page);
    await _settle(tester);
    final field = find.byType(TextFormField);
    final controller = tester.widget<TextFormField>(field).controller!;
    final error = AppLocalizations.of(page)!
        .connectWalletImportInvalidMnemonicWordCountError(3);
    await tester.enterText(field, 'one two three');
    await tester.tap(find.byType(FilledButton));
    await _settle(tester);
    expect(find.text(error), findsOneWidget);
    await tester.tap(find.text(AppLocalizations.of(page)!.commonCancel));
    await tester.pump();
    expect(controller.text, isEmpty);
    expect(find.text(error), findsNothing);
    expect(await prompt, isNull);
    await _settle(tester);
  });

  testWidgets('recovery phrase dispose clears retained controller',
      (tester) async {
    final page = await _page(tester);
    unawaited(showWalletRecoveryPhraseImportPrompt(context: page));
    await _settle(tester);
    final field = find.byType(TextFormField);
    final controller = tester.widget<TextFormField>(field).controller!;
    await tester.enterText(field, _dummyWords);
    await tester.pumpWidget(const SizedBox.shrink());
    expect(controller.text, isEmpty);
  });

  testWidgets('password submit clears both controllers before exit',
      (tester) async {
    final page = await _page(tester);
    final prompt = showWalletBackupPasswordPrompt(
      context: page,
      title: 'Backup password',
      description: 'Confirm the password.',
      confirm: true,
      actionLabel: 'Save',
    );
    await _settle(tester);
    final fields = find.byType(TextFormField);
    final first = tester.widgetList<TextFormField>(fields).first.controller!;
    final second = tester.widgetList<TextFormField>(fields).last.controller!;
    await tester.enterText(fields.at(0), 'long-enough');
    await tester.enterText(fields.at(1), 'long-enough');
    await tester.tap(find.text('Save'));
    await tester.pump();
    expect(first.text, isEmpty);
    expect(second.text, isEmpty);
    expect(await prompt, 'long-enough');
    await _settle(tester);
  });

  testWidgets('password cancel clears both fields and its error before exit',
      (tester) async {
    final page = await _page(tester);
    final prompt = showWalletBackupPasswordPrompt(
      context: page,
      title: 'Backup password',
      description: 'Confirm the password.',
      confirm: true,
      actionLabel: 'Save',
      verifyPassword: (_) async => false,
      incorrectPasswordMessage:
          AppLocalizations.of(page)!.walletBackupPasswordRefused,
    );
    await _settle(tester);
    final fields = find.byType(TextFormField);
    final first = tester.widgetList<TextFormField>(fields).first.controller!;
    final second = tester.widgetList<TextFormField>(fields).last.controller!;
    final l10n = AppLocalizations.of(page)!;
    final error = l10n.walletBackupPasswordsMismatchError;
    final wrongPassword = l10n.walletBackupPasswordRefused;
    await tester.enterText(fields.at(0), 'long-enough');
    await tester.enterText(fields.at(1), 'different');
    await tester.tap(find.text('Save'));
    await _settle(tester);
    expect(find.text(error), findsOneWidget);

    await tester.enterText(fields.at(1), 'long-enough');
    await tester.tap(find.text('Save'));
    await _settle(tester);
    expect(find.text(error), findsNothing);
    expect(find.text(wrongPassword), findsOneWidget);
    expect(
      find.byWidgetPredicate(
        (widget) =>
            widget is SizedBox && widget.width == 13 && widget.height == 13,
      ),
      findsOneWidget,
    );
    expect(first.text, 'long-enough');

    await tester.tap(find.text(AppLocalizations.of(page)!.commonCancel));
    await tester.pump();
    expect(first.text, isEmpty);
    expect(second.text, isEmpty);
    expect(find.text(wrongPassword), findsNothing);
    expect(await prompt, isNull);
    await _settle(tester);
  });

  testWidgets('password dialog dispose clears retained controllers',
      (tester) async {
    final page = await _page(tester);
    unawaited(showWalletBackupPasswordPrompt(
      context: page,
      title: 'Backup password',
      description: 'Confirm the password.',
      confirm: true,
    ));
    await _settle(tester);
    final fields = find.byType(TextFormField);
    final first = tester.widgetList<TextFormField>(fields).first.controller!;
    final second = tester.widgetList<TextFormField>(fields).last.controller!;
    await tester.enterText(fields.at(0), 'long-enough');
    await tester.enterText(fields.at(1), 'long-enough');
    await tester.pumpWidget(const SizedBox.shrink());
    expect(first.text, isEmpty);
    expect(second.text, isEmpty);
  });

  test('every other recovery phrase field does the same', () {
    for (final (path, fields) in const [
      ('lib/screens/web3/wallet/connectwallet_screen.dart', 2),
      ('lib/widgets/onboarding/onboarding_wallet_connect_step.dart', 1),
    ]) {
      final parts = File(path)
          .readAsStringSync()
          .split('controller: _mnemonicController,');
      expect(parts.length - 1, fields, reason: path);
      for (final part in parts.skip(1)) {
        final head = part.substring(0, part.indexOf('decoration:'));
        for (final flag in const [
          'autocorrect: false',
          'enableSuggestions: false',
          'enableIMEPersonalizedLearning: false',
        ]) {
          expect(head.contains(flag), isTrue, reason: '$path: $flag');
        }
      }
    }
  });

  for (final next in <String?>['y', null]) {
    testWidgets(
        'the account leaving (${next ?? 'signed out'}) ends the password step',
        (tester) async {
      final run = await _recover(tester);
      await _tap(tester, _usePassword);
      run.profile.become(next);
      await _settle(tester);
      expect(find.text(_usePassword), findsNothing);
      expect(run.results.single.kind, WalletRecoveryResultKind.cancelled);
    });
  }

  testWidgets(
      'account switch during passkey restore cancels and preserves next wallet',
      (tester) async {
    final answer = Completer<bool>();
    final run = await _recover(
      tester,
      passkeyError: 'pending',
      passkeyAnswer: answer,
      passkeySupportCheckForTesting: () async => true,
    );
    await _tap(tester, _usePasskey);
    expect(run.wallet.passkeyAttempts, 1);
    run.wallet.address = 'wallet-y';
    run.wallet.signer = true;
    run.profile.become('y');
    BackendApiService().refreshAuthSessionForTesting('session-y');
    answer.complete(true);
    await _settle(tester);
    expect(run.results.single.kind, WalletRecoveryResultKind.cancelled);
    expect(run.wallet.address, 'wallet-y');
    expect(run.wallet.signer, isTrue);
  }, skip: !kIsWeb || !AppConfig.isFeatureEnabled('walletBackupPasskeyWeb'));

  testWidgets(
      'account switch during managed reconnect cancels and preserves next wallet',
      (tester) async {
    final answer = Completer<ManagedWalletReconnectOutcome>();
    final run = await _recover(tester, managedAnswer: answer);
    run.wallet.address = 'wallet-y';
    run.wallet.signer = true;
    run.profile.become('y');
    BackendApiService().refreshAuthSessionForTesting('session-y');
    answer.complete(ManagedWalletReconnectOutcome.signerRestored);
    await _settle(tester);
    expect(run.results.single.kind, WalletRecoveryResultKind.cancelled);
    expect(run.wallet.address, 'wallet-y');
    expect(run.wallet.signer, isTrue);
  });

  testWidgets('sign out during password restore cancels without wallet write',
      (tester) async {
    final answer = Completer<bool>();
    final run = await _recover(tester, passwordAnswer: answer);
    await _tap(tester, _usePassword);
    await _submitPassword(tester);
    expect(run.wallet.restores, 1);
    run.wallet.address = 'wallet-y';
    run.wallet.signer = true;
    run.profile.become(null);
    BackendApiService().refreshAuthSessionForTesting('');
    answer.complete(true);
    await _settle(tester);
    expect(run.results.single.kind, WalletRecoveryResultKind.cancelled);
    expect(run.wallet.address, 'wallet-y');
    expect(run.wallet.signer, isTrue);
  });

  testWidgets(
      'account switch during phrase import cancels and preserves next wallet',
      (tester) async {
    final answer = Completer<bool>();
    final run = await _recover(
      tester,
      phraseAnswer: answer,
      phraseAddress: 'wallet-x',
    );
    await _tap(tester, _importPhrase);
    final field = find.byType(TextFormField);
    await tester.enterText(field, _dummyWords);
    await tester.tap(find.byType(FilledButton));
    await _settle(tester);
    expect(run.wallet.imports, 1);
    run.wallet.address = 'wallet-y';
    run.wallet.signer = true;
    run.profile.become('y');
    BackendApiService().refreshAuthSessionForTesting('session-y');
    answer.complete(true);
    await _settle(tester);
    expect(run.results.single.kind, WalletRecoveryResultKind.cancelled);
    expect(run.wallet.address, 'wallet-y');
    expect(run.wallet.signer, isTrue);
  });

  testWidgets('the account leaving ends the phrase step', (tester) async {
    final run = await _recover(tester);
    await _tap(tester, _importPhrase);
    run.profile.become('y');
    await _settle(tester);
    expect(find.text(_usePassword), findsNothing);
    expect(run.results.single.kind, WalletRecoveryResultKind.cancelled);
  });

  testWidgets('an account change during the PIN check restores nothing',
      (tester) async {
    final run = await _recover(tester);
    run.gate.answer = Completer<bool>();
    await _tap(tester, _usePassword);
    expect(find.byType(TextFormField), findsNothing);
    run.profile.become('y');
    run.gate.answer.complete(true);
    await _settle(tester);
    expect(run.wallet.restores, 0);
    expect(find.text(_usePassword), findsNothing);
    expect(run.results.single.kind, WalletRecoveryResultKind.cancelled);
  });

  for (final (name, loading) in const [('loading', true), ('unknown', false)]) {
    testWidgets('a profile arriving ($name before) does not cancel',
        (tester) async {
      final run = await _recover(tester, profile: _Profile(loading: loading));
      await _tap(tester, _usePassword);
      run.profile.become('x');
      await _settle(tester);
      await _submitPassword(tester);
      expect(run.wallet.restores, 1);
      expect(run.results, isEmpty);
      // The account that arrived is now the one held.
      run.profile.become('y');
      await _settle(tester);
      expect(find.text(_usePassword), findsNothing);
      expect(run.results.single.kind, WalletRecoveryResultKind.cancelled);
    });
  }

  for (final (name, cancel)
      in <(String, Future<void> Function(WidgetTester, _Run))>[
    (
      'password prompt',
      (tester, run) async {
        await _tap(tester, _usePassword);
        await _tap(tester, 'Cancel');
      }
    ),
    (
      'PIN check',
      (tester, run) async {
        run.gate.answer = Completer<bool>()..complete(false);
        await _tap(tester, _usePassword);
      }
    ),
    (
      'phrase prompt',
      (tester, run) async {
        await _tap(tester, _importPhrase);
        await _tap(tester, 'Cancel');
      }
    ),
  ]) {
    testWidgets('cancel in the $name leaves the choices as they were',
        (tester) async {
      final run = await _recover(
        tester,
        passkeyError: 'not available',
        passkeySupportCheckForTesting: () async => false,
      );
      await cancel(tester, run);
      expect(find.text(_usePasskey), findsNothing);
      expect(find.text('Passkey recovery unavailable'), findsNothing);
      expect(find.text(_passkeyText), findsNothing);
      expect(find.text(_usePassword), findsOneWidget);
      expect(find.text(_importPhrase), findsOneWidget);
      expect(run.results, isEmpty);
      expect(run.wallet.restores, 0);
    });
  }

  testWidgets(
      'unsupported web passkey omits the choice and keeps the other recovery routes',
      (tester) async {
    final run = await _recover(
      tester,
      passkeyError: 'not available',
      passkeySupportCheckForTesting: () async => false,
    );
    final l10n = AppLocalizations.of(tester.element(find.byType(Scaffold)))!;

    expect(find.text(_usePasskey), findsNothing);
    expect(find.text(_passkeyText), findsNothing);
    expect(find.text(_usePassword), findsOneWidget);
    expect(find.text(_importPhrase), findsOneWidget);
    expect(
        find.text(l10n.walletRecoveryContinueReadOnlyAction), findsOneWidget);
    expect(find.text(l10n.walletPhraseLossWarningTitle), findsNothing);

    await _tap(tester, _usePassword);
    expect(find.byType(TextFormField), findsOneWidget);
    await _tap(tester, l10n.commonCancel);
    expect(find.text(_usePassword), findsOneWidget);
    expect(find.text(l10n.walletPhraseLossWarningTitle), findsNothing);

    await _tap(tester, _importPhrase);
    expect(find.byType(TextFormField), findsOneWidget);
    await _tap(tester, l10n.commonCancel);
    expect(find.text(_importPhrase), findsOneWidget);
    expect(find.text(l10n.walletPhraseLossWarningTitle), findsNothing);

    await _tap(tester, l10n.walletRecoveryContinueReadOnlyAction);
    expect(run.results.single.kind, WalletRecoveryResultKind.readOnlyChosen);
    expect(run.wallet.passkeyAttempts, 0);
  });

  testWidgets('a wrong password stays in the prompt for a retry',
      (tester) async {
    final run = await _recover(
      tester,
      passkeyError: 'not available',
      passwordResults: <bool>[false, true],
    );
    await _tap(tester, _usePassword);
    final field = find.byType(TextFormField);
    final controller = tester.widget<TextFormField>(field).controller!;
    await tester.enterText(field, 'invented retry password');
    await tester.tap(find.byType(FilledButton));
    await _settle(tester);
    expect(find.byType(TextFormField), findsOneWidget);
    expect(controller.text, 'invented retry password');
    expect(
        find.text('The backup did not open. Check the password and try again.'),
        findsOneWidget);
    expect(run.wallet.restores, 1);

    await tester.tap(find.byType(FilledButton));
    await tester.pump();
    expect(controller.text, isEmpty);
    await _settle(tester);
    expect(run.wallet.restores, 2);
    expect(find.byType(TextFormField), findsNothing);
    expect(run.results.single.kind, WalletRecoveryResultKind.restored);
  });

  testWidgets('a second password press is ignored while verification runs',
      (tester) async {
    final answer = Completer<bool>();
    final run = await _recover(tester, passwordAnswer: answer);
    await _tap(tester, _usePassword);
    await tester.enterText(find.byType(TextFormField), 'invented waiting key');
    final submit = find.byType(FilledButton);
    await tester.tap(submit);
    await tester.pump();
    expect(run.wallet.restores, 1);
    expect(tester.widget<FilledButton>(submit).onPressed, isNull);
    await tester.tap(submit);
    await tester.pump();
    expect(run.wallet.restores, 1);

    answer.complete(false);
    await _settle(tester);
    expect(find.byType(TextFormField), findsOneWidget);
    expect(
        find.text('The backup did not open. Check the password and try again.'),
        findsOneWidget);
  });

  testWidgets('a phrase of another wallet says so, until the next attempt',
      (tester) async {
    const other = 'This recovery phrase belongs to a different wallet.';
    final run = await _recover(tester);
    await _tap(tester, _importPhrase);
    await tester.enterText(find.byType(TextFormField), _dummyWords);
    await tester.tap(find.byType(FilledButton));
    await _settle(tester);
    expect(find.text(other), findsOneWidget);
    expect(run.wallet.imports, 0);
    await _tap(tester, _usePassword);
    await _submitPassword(tester);
    await _tap(tester, 'Cancel');
    expect(find.text(other), findsNothing);
    expect(find.text(_fallbackText), findsOneWidget);
  });
}
