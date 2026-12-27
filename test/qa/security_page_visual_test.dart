import 'dart:async';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:art_kubus/l10n/app_localizations.dart';
import 'package:art_kubus/providers/security_gate_provider.dart';
import 'package:art_kubus/providers/wallet_provider.dart';
import 'package:art_kubus/screens/security/security_hub_screen.dart';
import 'package:art_kubus/widgets/security/security_hub_view.dart';
import 'package:art_kubus/widgets/wallet_backup_prompts.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../support/product_surface_harness.dart';
import '../support/qa_font_loader.dart';
import '../support/security_page_fixture.dart';

/// Frames of the security page and its dialogs; runs only when
/// KUBUS_SECURITY_FRAMES names a folder. Every value here is made up.
void main() {
  final folder = Platform.environment['KUBUS_SECURITY_FRAMES'];
  const looks = <(String, Size, Brightness, Locale, double)>[
    ('390-light-en', Size(390, 844), Brightness.light, Locale('en'), 1),
    ('390-dark-sl-13', Size(390, 844), Brightness.dark, Locale('sl'), 1.3),
    ('1440-light-en', Size(1440, 900), Brightness.light, Locale('en'), 1),
    ('1440-dark-sl', Size(1440, 900), Brightness.dark, Locale('sl'), 1),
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
      await tester.pump(const Duration(milliseconds: 300));
    }
  }

  Future<void> capture(WidgetTester tester, Size size, String file) async {
    await tester.runAsync(() async {
      final layer = tester.binding.renderViews.first.debugLayer! as OffsetLayer;
      final image = await layer.toImage(Offset.zero & size);
      final data = await image.toByteData(format: ui.ImageByteFormat.png);
      File('$folder/$file.png').writeAsBytesSync(data!.buffer.asUint8List());
      image.dispose();
    });
  }

  for (final (name, size, brightness, locale, scale) in looks) {
    final states = <String, (SecurityHubMode, SecurityWallet Function())>{
      'missing': (
        SecurityHubMode.manage,
        () => SecurityWallet(phraseDue: true, biometrics: true)
      ),
      'nothing': (
        SecurityHubMode.manage,
        () => SecurityWallet(
            pin: true, backup: true, passkeys: [securityRecoveryPasskey()])
      ),
      'required': (
        SecurityHubMode.requiredSetup,
        () => SecurityWallet(phraseDue: true)
      ),
      'unread': (
        SecurityHubMode.manage,
        () => SecurityWallet(pinReadFails: true)
      ),
    };
    for (final state in states.entries) {
      testWidgets('security ${state.key} $name', skip: folder == null,
          (tester) async {
        final prior = FlutterError.onError;
        final errors = await pumpProductSurface(
          tester,
          size: size,
          brightness: brightness,
          locale: locale,
          textScale: scale,
          profileProvider: SecuritySignedIn(),
          extraProviders: [
            ChangeNotifierProvider<WalletProvider>(
                create: (_) => state.value.$2()),
            ChangeNotifierProvider<SecurityGateProvider>(
                create: (_) => securityGate()),
          ],
          child: SecurityHubScreen(mode: state.value.$1),
        );
        await frames(tester);
        FlutterError.onError = prior;
        await capture(tester, size, '${state.key}-$name');
        if (errors.isNotEmpty) debugPrint('${state.key} $name: $errors');
        // The sheet and the dialog that only this page opens.
        if (state.key == 'nothing') {
          final l10n = lookupAppLocalizations(locale);
          for (final (file, label) in [
            ('pin-sheet', l10n.settingsSetPinDialogTitle),
            ('passkeys', l10n.securityHubManageWalletRecoveryPasskeys),
          ]) {
            final link = find.text(label);
            await tester.ensureVisible(link);
            await frames(tester, 2);
            await tester.tap(link);
            await frames(tester, 4);
            await capture(tester, size, '$file-$name');
            tester.state<NavigatorState>(find.byType(Navigator).first).pop();
            await frames(tester, 3);
          }
          tester
              .state<ScrollableState>(find.byType(Scrollable).first)
              .position
              .jumpTo(0);
          await frames(tester, 2);
        }
        // The long page, further down.
        for (var page = 2; page <= 3; page++) {
          final scrollable = find.byType(Scrollable).first;
          await tester.drag(scrollable, Offset(0, -size.height * .75));
          await frames(tester, 2);
          await capture(tester, size, '${state.key}-$name-$page');
        }
      });
    }

    testWidgets('security dialogs $name', skip: folder == null, (tester) async {
      late BuildContext page;
      final prior = FlutterError.onError;
      await pumpProductSurface(tester,
          size: size,
          brightness: brightness,
          locale: locale,
          textScale: scale, child: Builder(builder: (context) {
        page = context;
        return const Scaffold();
      }));
      FlutterError.onError = prior;
      Future<void> shot(String file, void Function() open) async {
        open();
        await frames(tester, 4);
        await capture(tester, size, 'dialog-$file-$name');
        Navigator.of(page, rootNavigator: true).pop();
        await frames(tester, 3);
      }

      await shot(
          'password',
          () => unawaited(showWalletBackupPasswordPrompt(
              context: page,
              title: 'Create encrypted backup',
              description: 'Choose a recovery password.',
              confirm: true)));
      await shot(
          'fallback',
          () => unawaited(showWalletRecoveryFallbackChoicePrompt(
              context: page,
              title: 'Restore wallet access',
              description: 'Choose how to restore this device.')));
      await shot('phrase',
          () => unawaited(showWalletRecoveryPhraseImportPrompt(context: page)));
      await shot(
          'name',
          () => unawaited(showWalletBackupTextPrompt(
              context: page,
              title: 'Add wallet recovery passkey',
              label: 'Passkey name',
              description: 'Used to restore local wallet access.',
              initialValue: 'This device')));
    });
  }
}
