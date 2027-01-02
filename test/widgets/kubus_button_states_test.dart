import 'package:art_kubus/providers/themeprovider.dart';
import 'package:art_kubus/utils/app_color_utils.dart';
import 'package:art_kubus/utils/kubus_family_tokens.dart';
import 'package:art_kubus/widgets/kubus_auth_method_button.dart';
import 'package:art_kubus/widgets/common/kubus_icon.dart';
import 'package:art_kubus/widgets/inline_loading.dart';
import 'package:art_kubus/widgets/kubus_button.dart';
import 'package:art_kubus/utils/kubus_color_roles.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

Widget _wrap(Widget child, {bool disableAnimations = false}) {
  return MaterialApp(
    home: MediaQuery(
      data: MediaQueryData(disableAnimations: disableAnimations),
      child: Scaffold(body: Center(child: child)),
    ),
  );
}

double _contrast(Color a, Color b) {
  final x = a.computeLuminance() + 0.05, y = b.computeLuminance() + 0.05;
  return x > y ? x / y : y / x;
}

/// The nearest drawn fill around [of], or the page ground.
Color _fill(WidgetTester tester, Finder of, Color ground) {
  for (final box in tester.widgetList<DecoratedBox>(
      find.ancestor(of: of, matching: find.byType(DecoratedBox)))) {
    final color = (box.decoration as BoxDecoration).color;
    if (color != null && color.a > 0) return color;
  }
  return ground;
}

Color? _side(WidgetTester tester, Finder button) {
  for (final box in tester.widgetList<DecoratedBox>(
      find.descendant(of: button, matching: find.byType(DecoratedBox)))) {
    final border = (box.decoration as BoxDecoration).border as Border?;
    if (border != null) return border.top.color;
  }
  for (final box in tester.widgetList<Container>(
      find.descendant(of: button, matching: find.byType(Container)))) {
    final decoration = box.decoration;
    if (decoration is BoxDecoration && decoration.border is Border) {
      return (decoration.border as Border).top.color;
    }
  }
  return null;
}

/// R63.1: one disabled look, with a label that can be read.
void _disabledLook() {
  for (final brightness in Brightness.values) {
    final family = brightness == Brightness.dark
        ? KubusFamilyColors.dark
        : KubusFamilyColors.light;
    Future<void> show(WidgetTester tester, Widget child) =>
        tester.pumpWidget(MaterialApp(
          theme: ThemeData(brightness: brightness),
          home: Scaffold(
              backgroundColor: family.ground, body: Center(child: child)),
        ));

    // Secondary; on a filled block in the dark theme ink (secondary reads
    // 4.45:1 there).
    void readable(Color label, Color fill, {bool filled = false}) {
      expect(label.a, 1, reason: 'no alpha');
      expect(fill.a, 1, reason: 'no alpha');
      expect(_contrast(label, fill), greaterThanOrEqualTo(4.5));
      expect(
          label,
          filled && brightness == Brightness.dark
              ? family.ink
              : family.secondary);
    }

    for (final (name, variant, form) in [
      ('filled form', KubusButtonVariant.primary, true),
      ('filled', KubusButtonVariant.primary, false),
      ('destructive form', KubusButtonVariant.destructive, true),
      ('destructive', KubusButtonVariant.destructive, false),
    ]) {
      testWidgets('disabled $name, ${brightness.name}', (tester) async {
        await show(
            tester,
            KubusButton(
                onPressed: null, label: 'Go', variant: variant, form: form));
        final label = find.text('Go');
        final fill = _fill(tester, label, family.ground);
        expect(fill, family.offset);
        readable(tester.widget<Text>(label).style!.color!, fill, filled: true);
        final side = _side(tester, find.byType(KubusButton))!;
        expect(side.a == 0 || side == family.offset, isTrue);
      });

      testWidgets('loading $name keeps its strength, ${brightness.name}',
          (tester) async {
        Widget button({required bool loading, VoidCallback? onPressed}) =>
            KubusButton(
                onPressed: onPressed,
                isLoading: loading,
                label: 'Go',
                variant: variant,
                form: form);
        await show(tester, button(loading: false, onPressed: () {}));
        final label = find.text('Go');
        final fill = _fill(tester, label, family.ground);
        final color = tester.widget<Text>(label).style!.color!;
        // Most callers drop the handler while the run is on.
        await show(tester, button(loading: true));
        final mark = find.byType(InlineLoading);
        expect(_fill(tester, mark, family.ground), fill);
        expect(tester.widget<InlineLoading>(mark).color, color);
        expect(fill.a, 1);
        expect(_contrast(color, fill), greaterThanOrEqualTo(4.5));
      });
    }

    testWidgets('disabled outlined, ${brightness.name}', (tester) async {
      await show(
          tester,
          const KubusButton(
              onPressed: null,
              label: 'Go',
              form: true,
              variant: KubusButtonVariant.secondary));
      final label = find.text('Go');
      readable(tester.widget<Text>(label).style!.color!,
          _fill(tester, label, family.ground));
      expect(_side(tester, find.byType(KubusButton)), family.secondary);
    });

    testWidgets('disabled method button, ${brightness.name}', (tester) async {
      await show(
          tester, const KubusAuthMethodButton(onPressed: null, label: 'Go'));
      final label = find.text('Go');
      readable(tester.widget<Text>(label).style!.color!,
          _fill(tester, label, family.ground));
    });

    testWidgets(
        'a loading method button keeps its strength, ${brightness.name}',
        (tester) async {
      await show(tester, KubusAuthMethodButton(onPressed: () {}, label: 'Go'));
      final color = tester.widget<Text>(find.text('Go')).style!.color;
      await show(
          tester,
          const KubusAuthMethodButton(
              onPressed: null,
              isLoading: true,
              loadingLabel: 'Go',
              label: 'Go'));
      expect(tester.widget<Text>(find.text('Go')).style!.color, color);
    });
  }
}

void main() {
  group('disabled look', _disabledLook);
  testWidgets('loading state shows a spinner and blocks taps', (tester) async {
    var pressed = 0;
    await tester.pumpWidget(
      _wrap(
        KubusButton(
          onPressed: () => pressed++,
          label: 'Continue',
          isLoading: true,
        ),
      ),
    );

    expect(find.byType(InlineLoading), findsOneWidget);
    expect(find.text('Continue'), findsNothing);
    await tester.tap(find.byType(KubusButton), warnIfMissed: false);
    expect(pressed, 0);
  });

  testWidgets('disabled state keeps the label and blocks taps', (tester) async {
    await tester.pumpWidget(
      _wrap(
        const KubusButton(
          onPressed: null,
          label: 'Continue',
        ),
      ),
    );

    expect(find.text('Continue'), findsOneWidget);
    final elevated = tester.widget<ElevatedButton>(find.byType(ElevatedButton));
    expect(elevated.onPressed, isNull);
  });

  testWidgets('accent variant computes a readable foreground for dark accents',
      (tester) async {
    // Oxblood — one of the selectable dark accents that used to yield
    // dark-on-dark CTAs when combined with a black default onPrimary.
    const oxblood = Color(0xFF7A2E2E);
    await tester.pumpWidget(
      MaterialApp(
        theme: ThemeData(
          brightness: Brightness.dark,
          colorScheme: const ColorScheme.dark(primary: oxblood),
          extensions: <ThemeExtension<dynamic>>[
            KubusColorRoles.dark.copyWith(
              userAccent: oxblood,
              onUserAccent: Colors.white,
            ),
          ],
        ),
        home: Scaffold(
          body: Center(
            child: KubusButton(
              onPressed: () {},
              label: 'Navigate',
              variant: KubusButtonVariant.accent,
            ),
          ),
        ),
      ),
    );

    final text = tester.widget<Text>(find.text('Navigate'));
    expect(text.style?.color, Colors.white);
  });

  testWidgets('accent variant computes a readable foreground for light accents',
      (tester) async {
    const amberGold = Color(0xFFB8860B);
    await tester.pumpWidget(
      MaterialApp(
        theme: ThemeData(
          colorScheme: const ColorScheme.light(primary: amberGold),
          extensions: <ThemeExtension<dynamic>>[
            KubusColorRoles.light.copyWith(
              userAccent: amberGold,
              onUserAccent: Colors.black,
            ),
          ],
        ),
        home: Scaffold(
          body: Center(
            child: KubusButton(
              onPressed: () {},
              label: 'Navigate',
              variant: KubusButtonVariant.accent,
            ),
          ),
        ),
      ),
    );

    final text = tester.widget<Text>(find.text('Navigate'));
    expect(text.style?.color, Colors.black);
  });

  testWidgets('destructive variant fills with the theme error color',
      (tester) async {
    await tester.pumpWidget(
      _wrap(
        KubusButton(
          onPressed: () {},
          label: 'Delete',
          variant: KubusButtonVariant.destructive,
        ),
      ),
    );

    final context = tester.element(find.text('Delete'));
    final scheme = Theme.of(context).colorScheme;
    final text = tester.widget<Text>(find.text('Delete'));
    expect(text.style?.color, AppColorUtils.onColor(scheme.error));
  });

  testWidgets('success state swaps the drawing for a restrained check',
      (tester) async {
    await tester.pumpWidget(
      _wrap(
        KubusButton(
          onPressed: () {},
          label: 'Wallet linked',
          glyph: KubusGlyph.close,
          isSuccess: true,
        ),
      ),
    );

    expect(find.byIcon(Icons.check_rounded), findsOneWidget);
    // The check is a drawing too; the button's own one is gone.
    expect(
      tester.widget<KubusIcon>(find.byType(KubusIcon)).glyph,
      isNot(KubusGlyph.close),
    );
  });

  testWidgets('state overlays are restrained and do not add a glow',
      (tester) async {
    await tester.pumpWidget(
      _wrap(
        KubusButton(
          onPressed: () {},
          label: 'Hover me',
        ),
      ),
    );

    final button = tester.widget<ElevatedButton>(find.byType(ElevatedButton));
    final overlay = button.style!.overlayColor!;
    expect(
      overlay.resolve(<WidgetState>{WidgetState.hovered})!.a,
      lessThan(0.1),
    );
    expect(
      overlay.resolve(<WidgetState>{WidgetState.focused})!.a,
      greaterThan(0.2),
    );
    expect(find.byType(AnimatedContainer), findsNothing);
  });

  testWidgets('reduced motion collapses interaction animations to zero',
      (tester) async {
    await tester.pumpWidget(
      _wrap(
        KubusButton(
          onPressed: () {},
          label: 'Calm',
        ),
        disableAnimations: true,
      ),
    );

    final scale = tester.widget<AnimatedScale>(
      find
          .descendant(
            of: find.byType(KubusButton),
            matching: find.byType(AnimatedScale),
          )
          .first,
    );
    expect(scale.duration, Duration.zero);
  });

  // Second review, 10: a caller's pale surface is not a see-through button.
  testWidgets('a filled button is solid, a quiet one stays see-through',
      (tester) async {
    const pale = Color(0x8A336699);
    Color? fill(String label) {
      for (final box in tester.widgetList<DecoratedBox>(find.ancestor(
          of: find.text(label), matching: find.byType(DecoratedBox)))) {
        final color = (box.decoration as BoxDecoration).color;
        if (color != null) return color;
      }
      return null;
    }

    for (final enabled in [true, false]) {
      await tester.pumpWidget(_wrap(Column(children: [
        KubusButton(
            onPressed: enabled ? () {} : null,
            label: 'Outlined',
            variant: KubusButtonVariant.secondary,
            backgroundColor: pale),
        KubusButton(
            onPressed: enabled ? () {} : null,
            label: 'Quiet',
            variant: KubusButtonVariant.quiet,
            backgroundColor: pale),
      ])));
      expect(fill('Outlined'), pale.withValues(alpha: 1));
      expect(fill('Quiet'), Colors.transparent);
    }
  });

  // Third review, 7: a running button keeps its name.
  testWidgets('fill and edge of a form button are one surface (N216)',
      (tester) async {
    Color? edge() {
      for (final box in tester.widgetList<Container>(find.descendant(
          of: find.byType(KubusButton), matching: find.byType(Container)))) {
        final decoration = box.decoration;
        if (decoration is BoxDecoration && decoration.border is Border) {
          return decoration.color;
        }
      }
      return null;
    }

    await tester.pumpWidget(
        _wrap(KubusButton(onPressed: () {}, label: 'Save', form: true)));
    expect(edge(), KubusFamilyColors.light.ink);
    await tester.pumpWidget(_wrap(KubusButton(
        onPressed: () {},
        label: 'Cancel',
        form: true,
        variant: KubusButtonVariant.secondary)));
    expect(edge(), isNull, reason: 'an outlined one stays on its ground');
  });

  testWidgets('a busy button is still named for a screen reader',
      (tester) async {
    final semantics = tester.ensureSemantics();
    await tester.pumpWidget(_wrap(Column(children: [
      KubusButton(onPressed: () {}, label: 'Send', isLoading: true),
      KubusAuthMethodButton(
          onPressed: () {}, label: 'Use a passkey', isLoading: true),
    ])));
    await tester.pump();
    for (final name in ['Send', 'Use a passkey']) {
      expect(find.bySemanticsLabel(name), findsOneWidget, reason: name);
    }
    semantics.dispose();
  });

  group('app theme', () {
    TestWidgetsFlutterBinding.ensureInitialized();
    for (final dark in <bool>[false, true]) {
      test(
          '${dark ? 'dark' : 'light'} Material buttons share the control '
          'shape', () {
        final provider = ThemeProvider();
        final theme = dark ? provider.darkTheme : provider.lightTheme;
        const expected =
            RoundedRectangleBorder(borderRadius: BorderRadius.zero);
        final none = <WidgetState>{};
        final shapes = <String, OutlinedBorder?>{
          'text': theme.textButtonTheme.style?.shape?.resolve(none),
          'filled': theme.filledButtonTheme.style?.shape?.resolve(none),
          'outlined': theme.outlinedButtonTheme.style?.shape?.resolve(none),
          'icon': theme.iconButtonTheme.style?.shape?.resolve(none),
          'elevated': theme.elevatedButtonTheme.style?.shape?.resolve(none),
        };
        shapes.forEach((name, shape) {
          expect(shape, expected, reason: '$name button shape');
        });
      });
    }
  });
}
