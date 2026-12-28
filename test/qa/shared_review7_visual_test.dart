import 'dart:async';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:art_kubus/l10n/app_localizations.dart';
import 'package:art_kubus/widgets/glass_components.dart';
import 'package:art_kubus/widgets/wallet_backup_prompts.dart';
import 'package:art_kubus/widgets/wallet_mnemonic_backup_prompt.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../support/product_surface_harness.dart';
import '../support/qa_font_loader.dart';

/// Frames of the dialogs review 6 touched; runs only when KUBUS_SHARED_FRAMES
/// names a folder. Every phrase here is made up.
const _words = 'one two three four five six';

void main() {
  final folder = Platform.environment['KUBUS_SHARED_FRAMES'];
  const looks = <(String, Size, Brightness, Locale)>[
    ('390-light-en', Size(390, 844), Brightness.light, Locale('en')),
    ('390-dark-sl', Size(390, 844), Brightness.dark, Locale('sl')),
    ('1440-light-sl', Size(1440, 900), Brightness.light, Locale('sl')),
    ('1440-dark-en', Size(1440, 900), Brightness.dark, Locale('en')),
  ];

  setUpAll(() async {
    if (folder == null) return;
    await QaFontLoader.ensureLoaded();
    Directory(folder).createSync(recursive: true);
  });
  setUp(() => SharedPreferences.setMockInitialValues(<String, Object>{}));

  Future<void> frames(WidgetTester tester, [int count = 6]) async {
    for (var i = 0; i < count; i++) {
      await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 20)));
      await tester.pump(const Duration(milliseconds: 250));
    }
  }

  for (final (name, size, brightness, locale) in looks) {
    testWidgets('review 6 dialogs $name', skip: folder == null, (tester) async {
      final l10n = lookupAppLocalizations(locale);
      late BuildContext page;
      final prior = FlutterError.onError;
      await pumpProductSurface(tester,
          size: size,
          brightness: brightness,
          locale: locale, child: Builder(builder: (context) {
        page = context;
        return const Scaffold();
      }));
      FlutterError.onError = prior;
      await frames(tester, 3);

      Future<void> capture(String file) async {
        await tester.runAsync(() async {
          final layer =
              tester.binding.renderViews.first.debugLayer! as OffsetLayer;
          final image = await layer.toImage(Offset.zero & size);
          final data = await image.toByteData(format: ui.ImageByteFormat.png);
          File('$folder/$file-$name.png')
              .writeAsBytesSync(data!.buffer.asUint8List());
          image.dispose();
        });
      }

      Future<void> close() async {
        Navigator.of(page, rootNavigator: true).pop();
        await frames(tester, 4);
      }

      Future<void> shot(String file, void Function() open) async {
        open();
        await frames(tester);
        await capture(file);
        await close();
      }

      // The gallery editor's actions, with nothing changed and with a change.
      for (final on in [false, true]) {
        final VoidCallback? act = on ? () {} : null;
        await shot(
            'buttons-${on ? 'on' : 'off'}',
            () => unawaited(showKubusDialog<void>(
                  context: page,
                  builder: (context) => KubusAlertDialog(
                    title: Text(l10n.galleryCurate),
                    content: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        OutlinedButton(
                            onPressed: act, child: Text(l10n.galleryReload)),
                        const SizedBox(height: 8),
                        FilledButton(
                            style: kubusDestructiveStyle(context),
                            onPressed: act,
                            child: Text(l10n.commonDelete)),
                      ],
                    ),
                    actions: [
                      TextButton(
                          onPressed: act,
                          child: Text(MaterialLocalizations.of(context)
                              .closeButtonLabel)),
                      OutlinedButton(
                          onPressed: act, child: Text(l10n.gallerySaveDraft)),
                      FilledButton(
                          onPressed: act, child: Text(l10n.galleryPublish)),
                    ],
                  ),
                )));
      }

      for (final (file, title, description) in [
        (
          'passkey-unavailable',
          l10n.walletRecoveryPasskeyUnavailableTitle,
          l10n.walletRecoveryPasskeyUnavailableDeviceDescription
        ),
        (
          'password-failed',
          l10n.walletRecoveryPasswordFailedTitle,
          l10n.walletRecoveryFallbackDescription
        ),
        (
          'other-wallet',
          l10n.walletRecoveryFallbackTitle,
          l10n.walletRecoveryPhraseOtherWalletDescription
        ),
      ]) {
        await shot(
            file,
            () => unawaited(showWalletRecoveryFallbackChoicePrompt(
                context: page, title: title, description: description)));
      }
      await shot(
          'password-prompt',
          () => unawaited(showWalletBackupPasswordPrompt(
              context: page,
              title: l10n.authRestoreWalletTitle,
              description: l10n.authRestoreWalletForAccountDescription,
              actionLabel: l10n.authRestoreWalletAction)));
      await shot('phrase-prompt',
          () => unawaited(showWalletRecoveryPhraseImportPrompt(context: page)));

      unawaited(showWalletMnemonicBackupPrompt(
          context: page, mnemonic: _words, address: 'sample'));
      await frames(tester);
      await capture('backup-off');
      await tester.enterText(find.byType(TextField), _words);
      await frames(tester, 3);
      await capture('backup-on');
      await close();

      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump(const Duration(seconds: 30));
    });
  }
}
