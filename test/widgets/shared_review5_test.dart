import 'dart:async';
import 'dart:io';

import 'package:art_kubus/config/config.dart';
import 'package:art_kubus/l10n/app_localizations.dart';
import 'package:art_kubus/providers/platform_provider.dart';
import 'package:art_kubus/providers/security_gate_provider.dart';
import 'package:art_kubus/providers/wallet_provider.dart';
import 'package:art_kubus/screens/settings_screen.dart';
import 'package:art_kubus/services/backend_api_service.dart';
import 'package:art_kubus/utils/kubus_color_roles.dart';
import 'package:art_kubus/utils/kubus_family_tokens.dart';
import 'package:art_kubus/widgets/common/subject_options_sheet.dart';
import 'package:art_kubus/widgets/glass_components.dart';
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
import '../support/settings_navigation.dart';
import 'package:art_kubus/widgets/common/kubus_problem_line.dart';

/// Review 5 of the shared parts and the rulings that came with it.
class _Wallet extends WalletProvider {
  _Wallet() : super(deferInit: true);
  @override
  Future<bool> hasPin() async => false;
  @override
  Future<bool> hasPinOrThrow() async => false;
  @override
  Future<bool> canUseBiometrics() async => false;
}

Future<void> _frames(WidgetTester tester, [int count = 12]) async {
  for (var i = 0; i < count; i++) {
    await tester
        .runAsync(() => Future<void>.delayed(const Duration(milliseconds: 20)));
    await tester.pump(const Duration(milliseconds: 250));
  }
}

Future<void> _leave(WidgetTester tester) async {
  await tester.pumpWidget(const SizedBox.shrink());
  await tester.pump(const Duration(seconds: 30));
}

/// R68: the square, the words at the left of the dialog, last before the
/// actions.
void _expectProblem(WidgetTester tester, String message, Finder leftEdge) {
  final problem = find.widgetWithText(KubusProblemLine, message);
  expect(problem, findsOneWidget);
  final square =
      find.descendant(of: problem, matching: find.byType(ColoredBox)).first;
  expect(tester.getSize(square), const Size.square(13));
  expect(tester.widget<ColoredBox>(square).color,
      KubusColorRoles.of(tester.element(problem)).destructive);
  expect(
      tester.getRect(square).left, closeTo(tester.getRect(leftEdge).left, 0.5));
}

Iterable<(String, String)> _dialogCalls() sync* {
  for (final entity in Directory('lib').listSync(recursive: true)) {
    if (entity is! File || !entity.path.endsWith('.dart')) continue;
    final path = entity.path.replaceAll(r'\', '/');
    if (path == 'lib/config/api_keys.dart') continue;
    final source = entity.readAsStringSync();
    for (final dialog in RegExp(r'\bKubusAlertDialog\(').allMatches(source)) {
      var depth = 0;
      var end = dialog.end - 1;
      for (; end < source.length; end++) {
        if (source[end] == '(') depth++;
        if (source[end] == ')' && --depth == 0) break;
      }
      final line =
          '\n'.allMatches(source.substring(0, dialog.start)).length + 1;
      yield ('$path:$line', source.substring(dialog.start, end));
    }
  }
}

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    installEmptySecureStorage();
    BackendApiService()
      ..resetCredentialStoreForTesting()
      ..setAuthTokenForTesting(null)
      ..setHttpClient(MockClient((_) async => http.Response('{}', 404)));
  });
  tearDown(() => BackendApiService().setHttpClient(http.Client()));

  Future<void> pumpSettings(WidgetTester tester, Locale locale,
      {Size size = const Size(390, 844), double scale = 1}) async {
    tester.platformDispatcher.textScaleFactorTestValue = scale;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    final prior = FlutterError.onError;
    await pumpProductSurface(tester,
        child: const SettingsScreen(),
        size: size,
        locale: locale,
        textScale: scale,
        signedInProfile: qa.qaOwner(),
        extraProviders: <SingleChildWidget>[
          ChangeNotifierProvider<PlatformProvider>.value(
              value: PlatformProvider()),
          ChangeNotifierProvider<WalletProvider>(create: (_) => _Wallet()),
          ChangeNotifierProvider<SecurityGateProvider>(
              create: (_) => SecurityGateProvider()),
        ]);
    FlutterError.onError = prior;
    await _frames(tester);
  }

  // 1: the two wallet warning titles on a narrow phone with large text.
  for (final locale in const [Locale('en'), Locale('sl')]) {
    final l10n = lookupAppLocalizations(locale);
    for (final (row, title) in [
      (
        l10n.settingsExportRecoveryPhraseTileTitle,
        l10n.settingsExportRecoveryPhraseDialogTitle
      ),
      (
        l10n.settingsImportWalletTileTitle,
        l10n.settingsImportWalletDialogTitle
      ),
    ]) {
      testWidgets('"$title" wraps inside its dialog at 320, text 2.0',
          skip: !AppConfig.allowsDestination('wallet'), (tester) async {
        await pumpSettings(tester, locale,
            size: const Size(320, 700), scale: 2);
        await openSetting(tester, 'settings_search');
        await tester.enterText(find.byType(TextField), row);
        await _frames(tester, 3);
        final result = find.descendant(
            of: find.byType(ListView), matching: find.text(row));
        await tester.ensureVisible(result);
        await tester.tap(result);
        await _frames(tester, 6);
        // The result opens the section; its row opens the dialog.
        await tester.ensureVisible(find.text(row).last);
        await tester.tap(find.text(row).last);
        await _frames(tester, 6);
        final dialog = find.byKey(const ValueKey('kubus_dialog_panel'));
        final words = find.descendant(of: dialog, matching: find.text(title));
        expect(tester.getRect(words).right,
            lessThanOrEqualTo(tester.getRect(dialog).right));
        final paragraph = tester.renderObject<RenderParagraph>(
            find.descendant(of: words, matching: find.byType(RichText)));
        var start = 0;
        for (final word in title.split(' ')) {
          final boxes = paragraph.getBoxesForSelection(TextSelection(
              baseOffset: start, extentOffset: start + word.length));
          expect(boxes.map((box) => box.top.round()).toSet(), hasLength(1),
              reason: '"$word" is cut across lines');
          start += word.length + 1;
        }
        await _leave(tester);
      });
    }
  }

  test('no dialog title is a row whose words cannot wrap', () {
    expect([
      for (final (where, call) in _dialogCalls())
        if (RegExp(r'title:\s*Row\(').hasMatch(call) &&
            !RegExp(r'\b(Expanded|Flexible)\(').hasMatch(call.substring(
                call.indexOf(RegExp(r'title:\s*Row\(')),
                call.contains('content:')
                    ? call.indexOf('content:')
                    : call.length)))
          where,
    ], isEmpty);
  });

  // 2: the family's ink for every Cancel and Close.
  test('no dialog greys its own actions', () {
    final grey = RegExp(r'\.outline\b|onSurface|\.foregroundMuted|'
        r'\.foregroundSubtle|\.secondary\b|Colors\.grey');
    expect([
      for (final (where, call) in _dialogCalls())
        if (call.contains('actions:'))
          for (final match
              in grey.allMatches(call.substring(call.indexOf('actions:'))))
            '$where ${match[0]}',
    ], isEmpty);
  });

  // 3: held, it was repaired with review 3.
  testWidgets('Delete in the subject options is the destructive colour',
      (tester) async {
    late BuildContext page;
    await pumpProductSurface(tester, child: Builder(builder: (context) {
      page = context;
      return const Scaffold();
    }));
    unawaited(showSubjectOptionsSheet(context: page, title: 'Work', actions: [
      SubjectOptionsAction(
          id: 'delete',
          icon: Icons.delete_outline,
          label: 'Delete',
          isDestructive: true,
          onSelected: () {}),
    ]));
    await tester.pumpAndSettle();
    final text = tester.widget<Text>(find.text('Delete'));
    expect(text.style!.color, KubusColorRoles.of(page).destructive);
  });

  // 4: the phone's recovery phrase sheet.
  for (final brightness in Brightness.values) {
    testWidgets(
        'the recovery phrase sheet has an ink button, '
        '${brightness.name}', (tester) async {
      late BuildContext page;
      await pumpProductSurface(tester, brightness: brightness,
          child: Builder(builder: (context) {
        page = context;
        return const Scaffold();
      }));
      unawaited(showWalletMnemonicBackupPrompt(
          context: page, mnemonic: 'one two three', address: 'sample'));
      await tester.pumpAndSettle();
      final button = tester.widget<FilledButton>(find.byType(FilledButton));
      final colors = KubusFamilyColors.of(page);
      expect(button.style!.backgroundColor!.resolve({}), colors.ink);
      expect(button.style!.foregroundColor!.resolve({}), colors.ground);
    });
  }

  // 5: Set PIN.
  testWidgets('Set PIN says the mismatch at the left, above its buttons',
      (tester) async {
    const locale = Locale('en');
    final l10n = lookupAppLocalizations(locale);
    await pumpSettings(tester, locale);
    await openSetting(tester, 'settings_row_security');
    await _frames(tester);
    final row = find.text(l10n.settingsSetPinTileTitle);
    await tester.scrollUntilVisible(row, 300,
        scrollable: find.byType(Scrollable).last);
    await tester.tap(row);
    await _frames(tester, 4);
    final fields = find.descendant(
        of: find.byType(KubusAlertDialog), matching: find.byType(TextField));
    await tester.enterText(fields.first, '1234');
    await tester.enterText(fields.last, '9999');
    await tester.tap(find.text(l10n.commonSave));
    await _frames(tester, 4);
    _expectProblem(tester, l10n.settingsPinMismatchError, fields.first);
    expect(tester.getRect(find.byType(KubusProblemLine)).top,
        greaterThan(tester.getRect(fields.last).bottom));
    await _leave(tester);
  });
}
