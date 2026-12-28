import 'dart:async';

import 'package:art_kubus/community/community_interactions.dart';
import 'package:art_kubus/l10n/app_localizations.dart';
import 'package:art_kubus/providers/community_interactions_provider.dart';
import 'package:art_kubus/screens/community/conversation_screen.dart';
import 'package:art_kubus/utils/kubus_family_tokens.dart';
import 'package:art_kubus/widgets/community/community_post_delete.dart';
import 'package:art_kubus/widgets/glass_components.dart';
import 'package:art_kubus/widgets/wallet_backup_prompts.dart';
import 'package:art_kubus/widgets/wallet_mnemonic_backup_prompt.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../support/product_surface_harness.dart';

/// The lead's look at frames shared-5: the six repairs.
const _phrase = 'one two three four five six';

Future<BuildContext> _page(
  WidgetTester tester, {
  Size size = const Size(390, 844),
  Locale locale = const Locale('en'),
  double textScale = 1,
}) async {
  late BuildContext page;
  tester.platformDispatcher.textScaleFactorTestValue = textScale;
  addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
  final prior = FlutterError.onError;
  await pumpProductSurface(tester,
      size: size,
      locale: locale,
      textScale: textScale,
      extraProviders: [
        ChangeNotifierProvider<CommunityInteractionsProvider>(
            create: (_) => CommunityInteractionsProvider()),
      ], child: Builder(builder: (context) {
    page = context;
    return const Scaffold();
  }));
  FlutterError.onError = prior;
  return page;
}

Future<void> _settle(WidgetTester tester) async {
  for (var i = 0; i < 12; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
}

Color _fill(WidgetTester tester, Finder button) => tester
    .widget<Material>(
        find.descendant(of: button, matching: find.byType(Material)).first)
    .color!;

TextStyle _drawn(WidgetTester tester, String text) => tester
    .renderObject<RenderParagraph>(find
        .descendant(of: find.text(text), matching: find.byType(RichText))
        .first)
    .text
    .style!;

void main() {
  setUp(() => SharedPreferences.setMockInitialValues(<String, Object>{}));

  for (final (name, size) in const [
    ('phone', Size(390, 844)),
    ('desktop', Size(1440, 900)),
  ]) {
    testWidgets('the recovery phrase prompt closes cleanly, $name',
        (tester) async {
      final page = await _page(tester, size: size);
      final l10n = AppLocalizations.of(page)!;
      bool? result;
      unawaited(showWalletMnemonicBackupPrompt(
              context: page, mnemonic: _phrase, address: 'sample')
          .then((value) => result = value));
      await _settle(tester);
      await tester.enterText(find.byType(TextField), _phrase);
      await tester.pump();
      final field =
          tester.widget<TextField>(find.byType(TextField)).controller!;
      await tester
          .tap(find.text(l10n.connectWalletMnemonicDialogConfirmButton));
      await _settle(tester);
      expect(tester.takeException(), isNull);
      expect(result, isTrue);
      expect(find.byType(TextField), findsNothing);
      // The typed words leave with the sheet.
      expect(field.text, isEmpty);
    });

    testWidgets('the recovery phrase prompt has the family look, $name',
        (tester) async {
      final page = await _page(tester, size: size);
      final l10n = AppLocalizations.of(page)!;
      unawaited(showWalletMnemonicBackupPrompt(
          context: page, mnemonic: _phrase, address: 'sample'));
      await _settle(tester);
      final ink = KubusFamilyColors.of(page).ink;
      expect(find.byType(LiquidGlassPanel), findsNothing);
      final warning = _drawn(tester, l10n.connectWalletMnemonicDialogWarning);
      expect(warning.color, ink);
      expect(warning.fontSize, greaterThanOrEqualTo(15));
      expect(
          tester.getSize(find.byKey(const ValueKey('mnemonic_warning_square'))),
          const Size(13, 13));
      for (final text in [
        l10n.connectWalletMnemonicDialogConfirmPrompt,
        l10n.connectWalletMnemonicDialogAddressLabel('sample'),
        l10n.connectWalletMnemonicDialogConfirmButton,
      ]) {
        expect(_drawn(tester, text).fontSize, greaterThanOrEqualTo(15),
            reason: text);
      }
      expect(
          tester
              .widget<SelectableText>(find.byType(SelectableText))
              .style!
              .fontSize,
          greaterThanOrEqualTo(15));
      final box = tester
          .widget<Container>(find.byKey(const ValueKey('mnemonic_phrase_box')));
      final decoration = box.decoration! as BoxDecoration;
      expect(decoration.borderRadius, isNull);
      expect((decoration.border! as Border).top.color, ink);
      final border = tester
          .widget<TextField>(find.byType(TextField))
          .decoration!
          .enabledBorder! as OutlineInputBorder;
      expect(border.borderRadius, BorderRadius.zero);
      expect(border.borderSide.color, ink);
      Navigator.of(page, rootNavigator: true).pop();
      await _settle(tester);
    });
  }

  testWidgets('the recovery choices are ink, outlined ink and a blue link',
      (tester) async {
    final page = await _page(tester);
    final l10n = AppLocalizations.of(page)!;
    unawaited(showWalletRecoveryFallbackChoicePrompt(
        context: page,
        title: l10n.walletRecoveryPasskeyUnavailableTitle,
        description: l10n.walletRecoveryPasskeyUnavailableDeviceDescription));
    await _settle(tester);
    final colors = KubusFamilyColors.of(page);
    final main =
        find.widgetWithText(FilledButton, l10n.walletRecoveryUsePasswordAction);
    final second = find.widgetWithText(
        OutlinedButton, l10n.walletRecoveryImportPhraseAction);
    expect(_fill(tester, main), colors.ink);
    final side = (tester
            .widget<Material>(find
                .descendant(of: second, matching: find.byType(Material))
                .first)
            .shape! as RoundedRectangleBorder)
        .side;
    expect(side.color, colors.ink);
    expect(_drawn(tester, l10n.walletRecoveryImportPhraseAction).color,
        colors.ink);
    final link = _drawn(tester, l10n.walletRecoveryContinueReadOnlyAction);
    expect(link.color, colors.active);
    expect(link.decoration, TextDecoration.underline);
    for (final text in [
      l10n.walletRecoveryUsePasswordAction,
      l10n.walletRecoveryImportPhraseAction,
      l10n.walletRecoveryContinueReadOnlyAction,
    ]) {
      expect(_drawn(tester, text).fontSize, greaterThanOrEqualTo(15));
    }
    Navigator.of(page, rootNavigator: true).pop();
    await _settle(tester);
  });

  testWidgets('post delete uses the buttons of the delete confirmation',
      (tester) async {
    final page = await _page(tester);
    final l10n = AppLocalizations.of(page)!;
    unawaited(confirmAndDeleteCommunityPost(
        context: page,
        post: CommunityPost(
            id: 'post-6',
            authorId: 'a',
            authorName: 'Ana',
            content: 'A mural.',
            timestamp: DateTime.utc(2026, 10, 1)),
        onDeleted: () {}));
    await _settle(tester);
    expect(find.widgetWithText(TextButton, l10n.commonCancel), findsOneWidget);
    final delete = find.widgetWithText(ElevatedButton, l10n.commonDelete);
    expect(delete, findsOneWidget);
    final shape = tester
        .widget<Material>(
            find.descendant(of: delete, matching: find.byType(Material)).first)
        .shape! as RoundedRectangleBorder;
    expect(shape.borderRadius, BorderRadius.zero);
    expect(tester.getSize(delete).height, greaterThanOrEqualTo(48));
    expect(_drawn(tester, l10n.commonDelete).fontSize, 17);
    Navigator.of(page, rootNavigator: true).pop();
    await _settle(tester);
  });

  for (final (language, width, scale, owner) in const [
    ('sl', 390.0, 1.0, 'Lastnik'),
    ('en', 320.0, 2.0, 'Owner'),
    ('sl', 320.0, 2.0, 'Lastnik'),
  ]) {
    testWidgets('member roles in the app\'s words, $language $width x$scale',
        (tester) async {
      final page = await _page(tester,
          size: Size(width, 700), locale: Locale(language), textScale: scale);
      unawaited(showKubusDialog<String?>(
        context: page,
        builder: (_) => const MembersDialog(
            isOwner: true,
            members: [
              {'wallet': 'w1', 'displayName': 'Ana', 'role': 'member'},
              {
                'wallet': 'w2',
                'displayName': 'Bor',
                'role': 'owner',
                'owner': true,
                'self': true,
              },
            ],
            conversationId: 'c1'),
      ));
      await _settle(tester);
      expect(tester.takeException(), isNull);
      for (final raw in const ['member', 'owner', 'Member', 'Član']) {
        expect(find.text(raw), findsNothing);
      }
      final paragraph = tester.renderObject<RenderParagraph>(find
          .descendant(of: find.text(owner), matching: find.byType(RichText))
          .first);
      // One line: no word is cut.
      expect(
          paragraph
              .getBoxesForSelection(
                  TextSelection(baseOffset: 0, extentOffset: owner.length))
              .map((box) => box.top.round())
              .toSet(),
          hasLength(1));
      // The owner manages the others, not themselves.
      expect(find.byType(PopupMenuButton<String>), findsOneWidget);
      Navigator.of(page, rootNavigator: true).pop();
      await _settle(tester);
    });
  }
}
