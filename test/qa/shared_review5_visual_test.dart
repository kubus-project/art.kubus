import 'dart:async';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:art_kubus/community/community_interactions.dart';
import 'package:art_kubus/config/config.dart';
import 'package:art_kubus/l10n/app_localizations.dart';
import 'package:art_kubus/providers/platform_provider.dart';
import 'package:art_kubus/providers/security_gate_provider.dart';
import 'package:art_kubus/providers/wallet_provider.dart';
import 'package:art_kubus/screens/community/conversation_screen.dart';
import 'package:art_kubus/screens/settings_screen.dart';
import 'package:art_kubus/services/backend_api_service.dart';
import 'package:art_kubus/widgets/common/subject_options_sheet.dart';
import 'package:art_kubus/widgets/community/community_post_delete.dart';
import 'package:art_kubus/widgets/glass_components.dart';
import 'package:art_kubus/widgets/wallet_backup_prompts.dart';
import 'package:art_kubus/widgets/wallet_mnemonic_backup_prompt.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:provider/provider.dart';
import 'package:provider/single_child_widget.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../helpers/secure_storage_absent.dart';
import '../support/product_surface_harness.dart';
import '../support/product_v5_qa_fixtures.dart' as qa;
import '../support/qa_font_loader.dart';
import '../support/settings_navigation.dart';

/// Frames of reviews 5 and 6; runs only when KUBUS_SHARED_FRAMES names a folder.
class _Wallet extends WalletProvider {
  _Wallet() : super(deferInit: true);
  @override
  Future<bool> hasPin() async => false;
  @override
  Future<bool> hasPinOrThrow() async => false;
  @override
  Future<bool> canUseBiometrics() async => false;
}

void main() {
  final folder = Platform.environment['KUBUS_SHARED_FRAMES'];
  const looks = <(String, Size, Brightness, Locale, double)>[
    ('390-light-en', Size(390, 844), Brightness.light, Locale('en'), 1),
    ('390-dark-sl', Size(390, 844), Brightness.dark, Locale('sl'), 1),
    ('320x2-light-sl', Size(320, 700), Brightness.light, Locale('sl'), 2),
    ('1440-light-en', Size(1440, 900), Brightness.light, Locale('en'), 1),
  ];

  setUpAll(() async {
    if (folder == null) return;
    await QaFontLoader.ensureLoaded();
    Directory(folder).createSync(recursive: true);
  });

  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    installEmptySecureStorage();
    BackendApiService()
      ..resetCredentialStoreForTesting()
      ..setAuthTokenForTesting('test-token')
      ..setHttpClient(MockClient((request) async =>
          http.Response('{}', request.method == 'DELETE' ? 500 : 404)));
  });
  tearDown(() => BackendApiService()
    ..setAuthTokenForTesting(null)
    ..setHttpClient(http.Client()));

  Future<void> frames(WidgetTester tester, [int count = 12]) async {
    for (var i = 0; i < count; i++) {
      await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 20)));
      await tester.pump(const Duration(milliseconds: 250));
    }
  }

  Future<void> capture(WidgetTester tester, String name, Size size) async {
    await tester.runAsync(() async {
      final layer = tester.binding.renderViews.first.debugLayer! as OffsetLayer;
      final image = await layer.toImage(Offset.zero & size);
      final data = await image.toByteData(format: ui.ImageByteFormat.png);
      File('$folder/$name.png').writeAsBytesSync(data!.buffer.asUint8List());
      image.dispose();
    });
  }

  Future<void> leave(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump(const Duration(seconds: 30));
  }

  for (final (name, size, brightness, locale, scale) in looks) {
    final l10n = lookupAppLocalizations(locale);

    Future<void> pump(WidgetTester tester, Widget child,
        {List<SingleChildWidget> extra = const []}) async {
      tester.platformDispatcher.textScaleFactorTestValue = scale;
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      final prior = FlutterError.onError;
      await pumpProductSurface(tester,
          child: child,
          size: size,
          brightness: brightness,
          locale: locale,
          textScale: scale,
          signedInProfile: qa.qaOwner(),
          extraProviders: extra);
      FlutterError.onError = prior;
      await frames(tester, 4);
    }

    testWidgets('settings dialogs $name',
        skip: folder == null || !AppConfig.allowsDestination('wallet'),
        (tester) async {
      for (final (file, row) in [
        ('phrase', l10n.settingsExportRecoveryPhraseTileTitle),
        ('import-wallet', l10n.settingsImportWalletTileTitle),
      ]) {
        await pump(tester, const SettingsScreen(), extra: [
          ChangeNotifierProvider<PlatformProvider>.value(
              value: PlatformProvider()),
          ChangeNotifierProvider<WalletProvider>(create: (_) => _Wallet()),
          ChangeNotifierProvider<SecurityGateProvider>(
              create: (_) => SecurityGateProvider()),
        ]);
        await frames(tester);
        await openSetting(tester, 'settings_search');
        await tester.enterText(find.byType(TextField), row);
        await frames(tester, 3);
        final result = find.descendant(
            of: find.byType(ListView), matching: find.text(row));
        await tester.ensureVisible(result);
        await tester.tap(result);
        await frames(tester, 6);
        await tester.ensureVisible(find.text(row).last);
        await tester.tap(find.text(row).last);
        await frames(tester, 6);
        expect(
            find.byKey(const ValueKey('kubus_dialog_panel')), findsOneWidget);
        await capture(tester, '$file-$name', size);
        await leave(tester);
      }
    });

    testWidgets('wallet prompts and sheets $name', skip: folder == null,
        (tester) async {
      late BuildContext page;
      await pump(tester, Builder(builder: (context) {
        page = context;
        return const Scaffold();
      }));
      Future<void> shot(String file, void Function() open) async {
        open();
        await frames(tester, 5);
        await capture(tester, '$file-$name', size);
        Navigator.of(page, rootNavigator: true).pop();
        await frames(tester, 4);
      }

      // The titles and sentences the recovery flow really passes.
      await shot(
          'password-failed',
          () => unawaited(showWalletRecoveryFallbackChoicePrompt(
              context: page,
              title: l10n.walletRecoveryPasswordFailedTitle,
              description: l10n.walletRecoveryFallbackDescription)));
      await shot(
          'passkey-unavailable',
          () => unawaited(showWalletRecoveryFallbackChoicePrompt(
              context: page,
              title: l10n.walletRecoveryPasskeyUnavailableTitle,
              description:
                  l10n.walletRecoveryPasskeyUnavailableDeviceDescription)));
      if (scale > 1) {
        unawaited(showWalletRecoveryFallbackChoicePrompt(
            context: page,
            title: l10n.walletRecoveryPasskeyUnavailableTitle,
            description:
                l10n.walletRecoveryPasskeyUnavailableDeviceDescription));
        await frames(tester, 5);
        await tester.ensureVisible(find.text(l10n.commonCancel));
        await frames(tester, 3);
        await capture(tester, 'passkey-unavailable-end-$name', size);
        Navigator.of(page, rootNavigator: true).pop();
        await frames(tester, 4);
      }
      await shot(
          'members',
          () => unawaited(showKubusDialog<String?>(
              context: page,
              builder: (_) => const MembersDialog(members: [
                    {'wallet': 'w1', 'displayName': 'Ana', 'role': 'member'},
                    {
                      'wallet': 'w2',
                      'displayName': 'Maja Kovač',
                      'username': 'majakovac',
                      'role': 'member'
                    },
                    {'wallet': 'w3', 'displayName': 'Bor', 'role': 'owner'},
                  ], conversationId: 'c1'))));
      await shot('phrase-prompt',
          () => unawaited(showWalletRecoveryPhraseImportPrompt(context: page)));
      await shot(
          'add-passkey',
          () => unawaited(showWalletBackupTextPrompt(
              context: page,
              title: l10n.securityHubAddWalletRecoveryPasskey,
              label: l10n.walletBackupProtectionPasskeyNameLabel,
              description: l10n.securityHubWalletRecoveryPasskeyDescription,
              initialValue: l10n.walletBackupProtectionDefaultPasskeyName,
              actionLabel: l10n.securityHubAddWalletRecoveryPasskey)));
      await shot(
          'subject-delete',
          () => unawaited(showSubjectOptionsSheet(
                  context: page,
                  title: l10n.commonEdit,
                  actions: [
                    SubjectOptionsAction(
                        id: 'delete',
                        icon: Icons.delete_outline,
                        label: l10n.commonDelete,
                        isDestructive: true,
                        onSelected: () {}),
                  ])));

      unawaited(confirmAndDeleteCommunityPost(
          context: page,
          post: CommunityPost(
              id: 'post-1',
              authorId: 'a',
              authorName: 'Ana',
              content: 'A mural.',
              timestamp: DateTime.utc(2026, 10, 1)),
          onDeleted: () {}));
      await frames(tester, 5);
      final delete = find.text(l10n.commonDelete);
      await tester.ensureVisible(delete);
      await tester.tap(delete);
      await frames(tester, 8);
      await capture(tester, 'post-delete-refused-$name', size);
      Navigator.of(page, rootNavigator: true).pop();
      await frames(tester, 4);
      unawaited(showWalletMnemonicBackupPrompt(
          context: page,
          mnemonic: 'one two three four five six',
          address: 'sample'));
      await frames(tester, 5);
      // Typed, so the button shows as it is when it can be pressed.
      await tester.enterText(
          find.byType(TextField), 'one two three four five six');
      await frames(tester, 3);
      await capture(tester, 'mnemonic-sheet-$name', size);
      Navigator.of(page, rootNavigator: true).pop();
      await frames(tester, 4);
      await leave(tester);
    });
  }
}
