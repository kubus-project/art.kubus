import 'package:art_kubus/l10n/app_localizations.dart';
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

    for (final width in <double>[1563, 1565, 1567]) {
      testWidgets('a centred page notice stays on the reading edge at $width',
          (tester) async {
        _view(tester, Size(width, 900));
        await tester.pumpWidget(_app(Center(
          child: SizedBox(
            width: KubusGrid.widest,
            child: const Scaffold(body: _body),
          ),
        )));
        await _show(tester);
        final box = tester.getRect(find.byKey(_notice));
        expect(
          box.left,
          closeTo(KubusGrid.outside(width) + KubusGrid.forWidth(width).readingX,
              0.5),
        );
        expect(box.width, closeTo(390, 0.5));
      });
    }

    for (final (width, left, right) in [
      // Up to a tablet it covers the "Nearby" bar whole, as on a phone.
      (390.0, 21.0, 369.0),
      (834.0, 21.0, 411.0),
      // The discovery path stands 40 from the edge and is 324 wide.
      (1100.0, 333.0, 723.0),
    ]) {
      testWidgets('over the map it stands clear of its corners at $width',
          (tester) async {
        _view(tester, Size(width, 900));
        await tester.pumpWidget(_app(const Scaffold(body: _body)));
        _messenger(tester).showKubusSnackBar(
            const SnackBar(content: Text('Saved.')),
            overMap: true);
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 400));
        final notice = tester.getRect(find.byKey(_notice));
        expect(notice.left, closeTo(left, .01));
        expect(notice.right, closeTo(right, .01));
      });
    }

    testWidgets('a long notice has its action under the words', (tester) async {
      _view(tester, const Size(390, 844));
      Future<(Rect, Rect)> shown(String words, String action) async {
        await tester.pumpWidget(_app(const Scaffold(body: _body)));
        _messenger(tester).showKubusSnackBar(SnackBar(
            content: Text(words),
            action: SnackBarAction(label: action, onPressed: () {})));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 400));
        return (
          tester.getRect(find.text(words)),
          tester.getRect(find.widgetWithText(TextButton, action))
        );
      }

      final (words, action) = await shown(
          'Your wallet is not set up on this device. '
              'Restore it, then add the marker.',
          'Restore wallet');
      expect(action.top, greaterThanOrEqualTo(words.bottom));
      final (short, beside) = await shown('Saved.', 'Undo');
      expect(beside.left, greaterThan(short.left));
      expect(beside.center.dy, closeTo(short.center.dy, 1));
      expect(tester.takeException(), isNull);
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

    // Who shows the notice on a very wide window: the window itself, a page
    // that keeps the centred columns, the shell beside its menu, and the shell
    // around a page that takes the whole window.
    final menu = KubusIslandMetrics.uprightInset(2560);
    Widget beside(double width) => Center(
          child: SizedBox(
            width: width,
            child: Builder(
              builder: (context) => MediaQuery(
                data: MediaQuery.of(context).copyWith(
                    size: Size(width, 1200),
                    padding: EdgeInsets.only(left: menu)),
                child: const Scaffold(body: _body),
              ),
            ),
          ),
        );
    for (final width in <double>[1500, 1700, 1920, 2560]) {
      for (final (host, home) in <(String, Widget)>[
        ('the window', const Scaffold(body: _body)),
        (
          'a centred page',
          const Center(
              child: SizedBox(width: 1440, child: Scaffold(body: _body)))
        ),
        ('the shell', beside(1440)),
        ('the shell around a full page', beside(width)),
      ]) {
        testWidgets('is 390 wide on the reading edge at $width in $host',
            (tester) async {
          _view(tester, Size(width, 1200));
          await tester.pumpWidget(_app(home));
          await _show(tester);
          final box = tester.getRect(find.byKey(_notice));
          expect(
              box.left,
              closeTo(
                  (width - 1440) / 2 + KubusGrid.forWidth(1440).readingX, 0.5));
          expect(box.width, closeTo(390, 0.5));
        });
      }
    }

    for (final width in <double>[600, 744]) {
      testWidgets('is 390 wide on a small tablet, at $width', (tester) async {
        _view(tester, Size(width, 1000));
        await tester.pumpWidget(_app(const Scaffold(body: _body)));
        await _show(tester);
        final box = tester.getRect(find.byKey(_notice));
        expect(box.left, 21);
        expect(box.width, 390);
      });
    }

    for (final (shown, turned) in <(double, double)>[
      (1440, 1366),
      (1440, 1100),
      (1440, 1024),
      (1440, 2560),
      (2560, 1440),
      (1440, 390),
      (390, 1440),
      (844, 390),
    ]) {
      testWidgets('its action answers after $shown became $turned',
          (tester) async {
        var pressed = 0;
        _view(tester, Size(shown, 900));
        await tester.pumpWidget(_app(const Scaffold(body: _body)));
        await _show(tester,
            persist: true,
            action: SnackBarAction(label: 'Retry', onPressed: () => pressed++));
        tester.view.physicalSize = Size(turned, 900);
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 400));
        await tester.tap(find.text('Retry'));
        expect(pressed, 1);
      });
    }

    testWidgets('leaves the page beside it free to press', (tester) async {
      _view(tester, const Size(1920, 900));
      var pressed = 0;
      await tester.pumpWidget(_app(Scaffold(
        body: Stack(children: [
          _body,
          Positioned(
            right: 260,
            bottom: 21,
            child: TextButton(
                onPressed: () => pressed++, child: const Text('Publish')),
          ),
        ]),
      )));
      await _show(tester);
      await tester.tap(find.text('Publish'));
      expect(pressed, 1);
      expect(find.text('Saved.'), findsOneWidget);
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
