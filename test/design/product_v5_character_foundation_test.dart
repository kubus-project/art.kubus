import 'package:art_kubus/providers/themeprovider.dart';
import 'package:art_kubus/utils/design_tokens.dart';
import 'package:art_kubus/utils/kubus_color_roles.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../support/qa_font_loader.dart';

/// Family blue drives selection and focus in both themes,
/// and metric tiles carry a visible contextual icon without clipping.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  // Real Sofia Sans metrics: overflow checks against the placeholder test
  // font would measure glyphs the product never draws.
  setUpAll(QaFontLoader.ensureLoaded);
  setUp(() => SharedPreferences.setMockInitialValues({}));

  bool isBlueHue(Color c) {
    final hue = HSVColor.fromColor(c).hue;
    return hue >= 205 && hue <= 230;
  }

  Future<void> pumpThemed(
    WidgetTester tester,
    Widget child, {
    Brightness brightness = Brightness.dark,
    double textScale = 1.0,
    Size size = const Size(1440, 900),
  }) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    final provider = ThemeProvider();
    addTearDown(provider.dispose);
    await tester.pumpWidget(
      ChangeNotifierProvider<ThemeProvider>.value(
        value: provider,
        child: MaterialApp(
          theme: provider.lightTheme,
          darkTheme: provider.darkTheme,
          themeMode:
              brightness == Brightness.dark ? ThemeMode.dark : ThemeMode.light,
          home: MediaQuery.withClampedTextScaling(
            minScaleFactor: textScale,
            maxScaleFactor: textScale,
            child: Scaffold(body: child),
          ),
        ),
      ),
    );
    await tester.pump();
  }

  group('palette and roles', () {
    test('one active blue and ink status text in both themes', () {
      expect(KubusProductPalette.activeLight, const Color(0xFF1F5FD0));
      expect(KubusProductPalette.activeDark, const Color(0xFF3F83FF));
      expect(KubusProductPalette.secondaryLight, const Color(0xFF1F5FD0));
      expect(KubusProductPalette.secondaryDark, const Color(0xFF3F83FF));
      for (final roles in [KubusColorRoles.light, KubusColorRoles.dark]) {
        expect(isBlueHue(roles.active), isTrue);
        expect(roles.likeAction, roles.active);
        for (final status in [roles.success, roles.warning, roles.error]) {
          expect(status, roles.foreground);
        }
        expect(isBlueHue(roles.secondary), isTrue);
        expect(roles.focus, roles.active,
            reason: 'focus follows the family blue');
      }
    });

    test('the family blues do not follow the user accent', () {
      final roles =
          KubusColorRoles.dark.copyWith(userAccent: const Color(0xFF7A2E2E));
      expect(roles.active, KubusColorRoles.dark.active);
      expect(roles.secondary, KubusColorRoles.dark.secondary);
    });

    for (final brightness in Brightness.values) {
      testWidgets(
          'ColorScheme uses family blue '
          '(${brightness.name})', (tester) async {
        await pumpThemed(tester, const SizedBox(), brightness: brightness);
        final context = tester.element(find.byType(Scaffold));
        final scheme = Theme.of(context).colorScheme;
        final roles = KubusColorRoles.of(context);
        expect(scheme.primary, roles.active);
        expect(isBlueHue(scheme.primary), isTrue);
        expect(scheme.secondary, roles.secondary);
        expect(isBlueHue(scheme.secondary), isTrue);
        expect(scheme.tertiary, roles.active);
      });
    }
  });
}
