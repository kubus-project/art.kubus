import 'dart:io';

import 'package:art_kubus/l10n/app_localizations.dart';
import 'package:art_kubus/utils/kubus_family_tokens.dart';
import 'package:art_kubus/widgets/common/kubus_icon.dart';
import 'package:art_kubus/widgets/common/kubus_sheet.dart';
import 'package:art_kubus/widgets/empty_state_card.dart';
import 'package:art_kubus/widgets/glass_components.dart';
import 'package:art_kubus/widgets/states/kubus_product_states.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

Widget _app(Widget home, {double scale = 1}) => MaterialApp(
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(context)
            .copyWith(textScaler: TextScaler.linear(scale)),
        child: child!,
      ),
      home: home,
    );

void _view(WidgetTester tester, Size size) {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
}

const _sheet = ValueKey('kubus_sheet');

Widget _opener(void Function(BuildContext) open) => Scaffold(
      body: Builder(
        builder: (context) => TextButton(
            onPressed: () => open(context), child: const Text('open')),
      ),
    );

void main() {
  test('desktop Add tag uses a sheet-owned controller', () {
    final source = File(
      'lib/screens/desktop/community/desktop_community_screen_parts/desktop_community_screen_p4.dart',
    ).readAsStringSync().replaceAll('\r\n', '\n');
    final start = source.indexOf('void _showAddTagDialog');
    final end = source.indexOf('Future<void> _showTagSearch', start);
    expect(start, isNot(-1));
    expect(end, greaterThan(start));
    final addTag = source.substring(start, end);
    expect(addTag, contains('showKubusSheet<void>'));
    expect(addTag, contains('KubusDisposedWithSheet('));
    expect(addTag, contains('onDispose: controller.dispose'));
  });

  testWidgets('the sheet is flat ground, square, with a 42 x 5 handle',
      (tester) async {
    _view(tester, const Size(390, 844));
    await tester
        .pumpWidget(_app(_opener((context) => showModalBottomSheet<void>(
              context: context,
              backgroundColor: Colors.transparent,
              builder: (_) => const BackdropGlassSheet(child: Text('row')),
            ))));
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    final material = tester.widget<Material>(find.byKey(_sheet));
    expect(material.color, KubusFamilyColors.light.ground);
    expect(material.borderRadius, isNull);
    expect(material.shape, isNull);
    expect(find.byType(LiquidGlassPanel), findsNothing);
    expect(find.byType(BackdropFilter), findsNothing);
    expect(tester.getSize(find.byKey(const ValueKey('kubus_sheet_handle'))),
        const Size(42, 5));
    final box = tester.getRect(find.byKey(_sheet));
    expect(box.left, 0);
    expect(box.right, 390);
    expect(box.bottom, 844);
  });

  testWidgets('showKubusSheet: a sheet on a phone, rows 56, long list scrolls',
      (tester) async {
    _view(tester, const Size(390, 600));
    var picked = 0;
    await tester.pumpWidget(_app(_opener((context) => showKubusSheet<void>(
          context: context,
          title: 'More',
          builder: (_) => Column(children: [
            for (var i = 0; i < 20; i++)
              ListTile(title: Text('Row $i'), onTap: () => picked = i),
          ]),
        ))));
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(find.byKey(_sheet), findsOneWidget);
    expect(tester.getSize(find.widgetWithText(ListTile, 'Row 0')).height, 56);
    await tester.ensureVisible(find.text('Row 19'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Row 19'));
    expect(picked, 19);
  });

  testWidgets('showKubusSheet: a centred 532 panel on a desktop',
      (tester) async {
    _view(tester, const Size(1440, 900));
    await tester.pumpWidget(_app(_opener((context) => showKubusSheet<void>(
          context: context,
          title: 'More',
          builder: (_) => const Text('rows'),
        ))));
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    final box =
        tester.getRect(find.byKey(const ValueKey('kubus_dialog_panel')));
    expect(box.width, 532);
    expect(box.center, const Offset(720, 450));
    expect(find.byKey(_sheet), findsNothing);
    // The cross ends on the content's edge, and by default a tap beside the
    // window loses nothing.
    expect(tester.getRect(find.byType(KubusIcon)).right, box.right - 34);
    await tester.tapAt(const Offset(20, 20));
    await tester.pumpAndSettle();
    expect(find.text('rows'), findsOneWidget);
  });

  testWidgets('sheet owned resources are disposed after the sheet leaves',
      (tester) async {
    _view(tester, const Size(390, 600));
    var disposed = false;
    await tester.pumpWidget(_app(_opener((context) => showKubusSheet<void>(
          context: context,
          title: 'Add tag',
          builder: (sheetContext) => KubusDisposedWithSheet(
            onDispose: () => disposed = true,
            child: TextButton(
              onPressed: () => Navigator.of(sheetContext).pop(),
              child: const Text('Close sheet'),
            ),
          ),
        ))));
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    expect(disposed, isFalse);

    await tester.tap(find.text('Close sheet'));
    await tester.pumpAndSettle();
    expect(disposed, isTrue);
  });

  testWidgets('a page state stands at 21, without icon or box, one ink action',
      (tester) async {
    _view(tester, const Size(390, 844));
    var retried = 0;
    await tester.pumpWidget(_app(Scaffold(
      body: KubusStateView(
          kind: KubusFailureKind.server,
          onRetry: () => retried++,
          onBack: () {}),
    )));
    await tester.pumpAndSettle();
    final l10n = lookupAppLocalizations(const Locale('en'));
    expect(find.byType(Icon), findsNothing);
    expect(tester.getTopLeft(find.text(l10n.stateServerTitle)).dx, 21);
    final title = tester.widget<Text>(find.text(l10n.stateServerTitle));
    expect(title.textSpan!.style!.fontSize, 24);
    final retry = find.widgetWithText(TextButton, l10n.commonRetry);
    expect(tester.getSize(retry).height, 48);
    final colors = KubusFamilyColors.light;
    ButtonStyle style(Finder f) => tester.widget<TextButton>(f).style!;
    expect(style(retry).backgroundColor!.resolve({}), colors.ink);
    expect(
        style(find.widgetWithText(TextButton, l10n.commonBack))
            .backgroundColor!
            .resolve({}),
        Colors.transparent);
    await tester.tap(retry);
    expect(retried, 1);
  });

  testWidgets('a page state on a desktop starts on the reading edge',
      (tester) async {
    _view(tester, const Size(1440, 900));
    await tester.pumpWidget(_app(
        const Scaffold(body: KubusStateView(kind: KubusFailureKind.offline))));
    await tester.pumpAndSettle();
    final l10n = lookupAppLocalizations(const Locale('en'));
    expect(tester.getTopLeft(find.text(l10n.stateOfflineTitle)).dx,
        closeTo(KubusGrid.forWidth(1440).readingX, 0.5));
    expect(tester.getTopLeft(find.text(l10n.stateOfflineTitle)).dy,
        closeTo(KubusSpace.s21, 0.5));
  });

  testWidgets('a long state at 2.0 on 320 does not overflow', (tester) async {
    _view(tester, const Size(320, 480));
    await tester.pumpWidget(_app(
        Scaffold(
          body: KubusStateView(
              kind: KubusFailureKind.unknown, onRetry: () {}, onBack: () {}),
        ),
        scale: 2));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  });

  testWidgets('the empty card stands on the start edge without icon or box',
      (tester) async {
    _view(tester, const Size(390, 844));
    var taps = 0;
    await tester.pumpWidget(_app(Scaffold(
      body: Column(children: [
        EmptyStateCard(
          icon: Icons.star,
          title: 'No records',
          description: 'Create one.',
          showAction: true,
          actionLabel: 'Create',
          onAction: () => taps++,
        ),
      ]),
    )));
    expect(find.byIcon(Icons.star), findsNothing);
    expect(tester.getTopLeft(find.text('No records')).dx, 21);
    expect(tester.getTopLeft(find.text('Create one.')).dx, 21);
    await tester.tap(find.text('Create'));
    expect(taps, 1);
  });
}
