import 'package:art_kubus/l10n/app_localizations.dart';
import 'package:art_kubus/screens/desktop/desktop_shell_registry.dart';
import 'package:art_kubus/utils/kubus_family_tokens.dart';
import 'package:art_kubus/widgets/glass_components.dart';
import 'package:art_kubus/widgets/kubus_snackbar.dart';
import 'package:art_kubus/widgets/navigation/kubus_island.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

const _notice = ValueKey('kubus_notice');
const _dialog = ValueKey('kubus_dialog_panel');

Widget _app(Widget home, {bool reduced = false, double scale = 1}) =>
    MaterialApp(
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(context).copyWith(
            disableAnimations: reduced, textScaler: TextScaler.linear(scale)),
        child: child!,
      ),
      home: home,
    );

void _view(WidgetTester tester, Size size) {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
}

ScaffoldMessengerState _messenger(WidgetTester tester) =>
    ScaffoldMessenger.of(tester.element(find.byKey(const Key('body'))));

const _body = SizedBox.expand(key: Key('body'));

Future<void> _show(
  WidgetTester tester, {
  SnackBarAction? action,
  KubusSnackBarTone? tone,
  bool persist = false,
}) async {
  _messenger(tester).showKubusSnackBar(
    SnackBar(content: const Text('Saved.'), action: action),
    tone: tone,
    persist: persist,
  );
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 400));
}

Future<void> _openDialog(WidgetTester tester) async {
  await tester.tap(find.text('open'));
}

Widget _opener({VoidCallback? onConfirm, Color? background}) => Scaffold(
      body: Builder(
        builder: (context) => TextButton(
          onPressed: () => showKubusDialog<void>(
            context: context,
            builder: (ctx) => KubusAlertDialog(
              backgroundColor: background,
              title: const Text('Title'),
              content: const Text('Body'),
              actions: [
                TextButton(
                    onPressed: () => Navigator.of(ctx).pop(),
                    child: const Text('Cancel')),
                FilledButton(
                    onPressed: onConfirm ?? () {}, child: const Text('Save')),
              ],
            ),
          ),
          child: const Text('open'),
        ),
      ),
    );

void main() {
  group('notice', () {
    testWidgets('stands at 21 from the edges without an island',
        (tester) async {
      _view(tester, const Size(390, 844));
      await tester.pumpWidget(_app(const Scaffold(body: _body)));
      await _show(tester);
      final box = tester.getRect(find.byKey(_notice));
      expect(box.left, 21);
      expect(box.right, 369);
      expect(box.bottom, 844 - 21);
      expect(find.byType(LiquidGlassPanel), findsNothing);
      final material = tester.widget<ColoredBox>(find
          .descendant(
              of: find.byKey(_notice), matching: find.byType(ColoredBox))
          .first);
      expect(material.color, KubusFamilyColors.light.ground);
    });

    testWidgets('stands 13 above the island', (tester) async {
      _view(tester, const Size(390, 844));
      await tester.pumpWidget(_app(Builder(
        builder: (context) => const Scaffold(
          extendBody: true,
          body: _body,
          bottomNavigationBar: SizedBox(height: 90),
        ),
      )));
      await _show(tester);
      expect(tester.getRect(find.byKey(_notice)).bottom, 844 - 90 - 13.0);
    });

    testWidgets('is 390 wide on the reading edge of a wide page',
        (tester) async {
      _view(tester, const Size(1440, 900));
      await tester.pumpWidget(_app(const Scaffold(body: _body)));
      await _show(tester);
      final box = tester.getRect(find.byKey(_notice));
      expect(box.left, closeTo(KubusGrid.forWidth(1440).readingX, 0.5));
      expect(box.width, closeTo(390, 0.5));
    });

    testWidgets('speaks its tone and keeps the action', (tester) async {
      final semantics = tester.ensureSemantics();
      var pressed = 0;
      _view(tester, const Size(390, 844));
      await tester.pumpWidget(_app(const Scaffold(body: _body)));
      await _show(tester,
          tone: KubusSnackBarTone.error,
          action: SnackBarAction(label: 'Retry', onPressed: () => pressed++));
      expect(find.bySemanticsLabel(RegExp('Error')), findsWidgets);
      expect(find.byType(Icon), findsNothing);
      await tester.tap(find.text('Retry'));
      expect(pressed, 1);
      expect(tester.getSize(find.widgetWithText(TextButton, 'Retry')).height,
          greaterThanOrEqualTo(44));
      semantics.dispose();
    });

    testWidgets('stands on the same edge beside the desktop menu',
        (tester) async {
      _view(tester, const Size(1440, 900));
      // The shell gives its messenger surfaces the width right of the menu.
      await tester.pumpWidget(_app(Builder(builder: (context) {
        DesktopShellRegistry.instance.register(context);
        return MediaQuery(
          data: MediaQuery.of(context).copyWith(
              padding:
                  EdgeInsets.only(left: KubusIslandMetrics.uprightInset(1440))),
          child: const Scaffold(body: _body),
        );
      })));
      await _show(tester);
      final box = tester.getRect(find.byKey(_notice));
      expect(box.left, closeTo(KubusGrid.forWidth(1440).readingX, 0.5));
      expect(box.width, closeTo(390, 0.5));
    });

    testWidgets('leaves after four seconds, eight with a button',
        (tester) async {
      _view(tester, const Size(390, 844));
      await tester.pumpWidget(_app(const Scaffold(body: _body)));
      await _show(tester,
          action: SnackBarAction(label: 'Retry', onPressed: () {}));
      await tester.pump(const Duration(seconds: 7));
      await tester.pump(const Duration(milliseconds: 400));
      expect(find.text('Saved.'), findsOneWidget);
      await tester.pump(const Duration(seconds: 1));
      await tester.pumpAndSettle();
      expect(find.text('Saved.'), findsNothing);
      await _show(tester);
      await tester.pump(const Duration(seconds: 5));
      await tester.pumpAndSettle();
      expect(find.text('Saved.'), findsNothing);
      await _show(tester,
          persist: true,
          action: SnackBarAction(label: 'Sign in', onPressed: () {}));
      await tester.pump(const Duration(seconds: 30));
      await tester.pumpAndSettle();
      expect(find.text('Saved.'), findsOneWidget);
    });

    testWidgets('reduced motion shows the end state at once', (tester) async {
      _view(tester, const Size(390, 844));
      await tester.pumpWidget(_app(const Scaffold(body: _body), reduced: true));
      _messenger(tester)
          .showKubusSnackBar(const SnackBar(content: Text('Saved.')));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 1));
      expect(tester.getRect(find.byKey(_notice)).bottom, 844 - 21);
    });

    testWidgets('long text at 2.0 on 320 does not overflow', (tester) async {
      _view(tester, const Size(320, 700));
      await tester.pumpWidget(_app(const Scaffold(body: _body), scale: 2));
      _messenger(tester).showKubusSnackBar(SnackBar(
        content: const Text('Nothing was saved because there is no network.'),
        action: SnackBarAction(label: 'Try again', onPressed: () {}),
      ));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      final box = tester.getRect(find.byKey(_notice));
      expect(box.left, 21);
      expect(box.right, 299);
    });
  });

  group('dialog', () {
    testWidgets('stands at the foot of a phone', (tester) async {
      _view(tester, const Size(390, 844));
      await tester.pumpWidget(_app(_opener()));
      await _openDialog(tester);
      await tester.pumpAndSettle();
      final box = tester.getRect(find.byKey(_dialog));
      expect(box.left, 21);
      expect(box.right, 369);
      expect(box.bottom, 844 - 55);
      expect(find.byType(LiquidGlassPanel), findsNothing);
      expect(find.byType(BackdropFilter), findsNothing);
      expect(tester.getSize(find.byType(FilledButton)).height,
          greaterThanOrEqualTo(48));
    });

    testWidgets(
        'is 532 wide and centred on a desktop, whatever the caller '
        'passes as background', (tester) async {
      _view(tester, const Size(1440, 900));
      await tester.pumpWidget(_app(_opener(background: Colors.red)));
      await _openDialog(tester);
      await tester.pumpAndSettle();
      final box = tester.getRect(find.byKey(_dialog));
      expect(box.width, 532);
      expect(box.center, const Offset(720, 450));
      final material = tester.widget<Material>(find
          .descendant(of: find.byKey(_dialog), matching: find.byType(Material))
          .first);
      expect(material.color, KubusFamilyColors.light.ground);
    });

    testWidgets('rises 8 px in 180 ms, not at all with reduced motion',
        (tester) async {
      _view(tester, const Size(390, 844));
      await tester.pumpWidget(_app(_opener()));
      await _openDialog(tester);
      await tester.pump();
      expect(tester.getRect(find.byKey(_dialog)).bottom, 844 - 55 + 8);
      await tester.pump(const Duration(milliseconds: 181));
      expect(tester.getRect(find.byKey(_dialog)).bottom, 844 - 55);
    });

    testWidgets('reduced motion shows the dialog in place', (tester) async {
      _view(tester, const Size(390, 844));
      await tester.pumpWidget(_app(_opener(), reduced: true));
      await _openDialog(tester);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 1));
      expect(tester.getRect(find.byKey(_dialog)).bottom, 844 - 55);
    });

    testWidgets('three actions and long text fit 320 at 2.0', (tester) async {
      _view(tester, const Size(320, 568));
      await tester.pumpWidget(_app(
          Scaffold(
            body: Builder(
              builder: (context) => TextButton(
                onPressed: () => showKubusDialog<void>(
                  context: context,
                  builder: (ctx) => KubusAlertDialog(
                    title: const Text('Remove this collection from here?'),
                    content:
                        Text(List.filled(30, 'This cannot be undone. ').join()),
                    actions: [
                      TextButton(onPressed: () {}, child: const Text('Cancel')),
                      TextButton(
                          onPressed: () {}, child: const Text('Keep a copy')),
                      FilledButton(
                          onPressed: () {},
                          child: const Text('Remove collection')),
                    ],
                  ),
                ),
                child: const Text('open'),
              ),
            ),
          ),
          scale: 2));
      await _openDialog(tester);
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      await tester.ensureVisible(find.text('Remove collection'));
      await tester.pumpAndSettle();
      expect(find.text('Remove collection').hitTestable(), findsOneWidget);
    });
  });
}
