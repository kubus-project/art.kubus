import 'dart:async';

import 'package:art_kubus/l10n/app_localizations.dart';
import 'package:art_kubus/l10n/app_localizations_en.dart';
import 'package:art_kubus/screens/security/two_step_codes_view.dart';
import 'package:art_kubus/widgets/common/kubus_check_square.dart';
import 'package:art_kubus/widgets/wallet_mnemonic_backup_prompt.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

/// An iPhone that cannot protect a copy makes none, and the page that was
/// asked says so once.
void main() {
  final l10n = AppLocalizationsEn();
  const channel = MethodChannel('art.kubus/clipboard');

  Future<void> pump(WidgetTester tester, Widget child) async {
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        channel, (_) async => throw PlatformException(code: 'unavailable'));
    addTearDown(() => tester.binding.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, null));
    tester.view
      ..physicalSize = const Size(390, 1400)
      ..devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(MaterialApp(
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      home: Scaffold(body: SingleChildScrollView(child: child)),
    ));
  }

  Future<void> copyAndExpect(WidgetTester tester, String label) async {
    await tester.tap(find.text(label));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    expect(find.text(l10n.twoStepClipboardUnavailable), findsOneWidget);
  }

  testWidgets('the recovery codes', (tester) async {
    await pump(
        tester, TwoStepCodesView(codes: const ['one', 'two'], onDone: () {}));
    await copyAndExpect(tester, l10n.twoStepRecoveryCodesCopyAll);
    expect(find.text(l10n.twoStepKeyCopied), findsNothing);
    expect(tester.widget<KubusCheckRow>(find.byType(KubusCheckRow)).onChanged,
        isNull,
        reason: 'codes nobody took cannot be marked as saved');
  }, variant: TargetPlatformVariant.only(TargetPlatform.iOS));

  testWidgets('the words of a new wallet', (tester) async {
    await pump(
        tester,
        Builder(
            builder: (context) => TextButton(
                onPressed: () => unawaited(showWalletMnemonicBackupPrompt(
                    context: context,
                    mnemonic: 'alpha beta gamma',
                    address: 'So11111111111111111111111111111111111111112')),
                child: const Text('open'))));
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    await copyAndExpect(tester, l10n.commonCopy);
    expect(find.text(l10n.mnemonicRevealCopiedToast), findsNothing);
  }, variant: TargetPlatformVariant.only(TargetPlatform.iOS));
}
