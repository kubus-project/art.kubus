import 'package:art_kubus/providers/themeprovider.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('saved former default follows the family blue', () async {
    SharedPreferences.setMockInitialValues({'accent_color': 0xFF00766A});
    final provider = ThemeProvider();
    addTearDown(provider.dispose);
    await pumpEventQueue();
    expect(provider.accentColor, const Color(0xFF1F5FD0));
    await provider.setThemeMode(ThemeMode.dark);
    expect(provider.accentColor, const Color(0xFF3F83FF));
    expect(provider.selectedAccentChoice,
        ThemeProvider.availableAccentColors.first);
    await provider.setAccentColor(ThemeProvider.availableAccentColors.last);
    expect(provider.accentColor, ThemeProvider.availableAccentColors.last);
    expect(
        provider.lightTheme.scaffoldBackgroundColor, const Color(0xFFF4F5F2));
    expect(provider.darkTheme.scaffoldBackgroundColor, const Color(0xFF11181B));
    for (final theme in [provider.lightTheme, provider.darkTheme]) {
      expect(theme.scaffoldBackgroundColor, theme.colorScheme.surface);
    }
  });

  test('first-run theme follows the platform brightness', () async {
    SharedPreferences.setMockInitialValues(const <String, Object>{});
    final provider = ThemeProvider();
    addTearDown(provider.dispose);

    await pumpEventQueue();

    expect(provider.isInitialized, isTrue);
    expect(provider.themeMode, ThemeMode.system);
  });

  test('a text action is blue and underlined, and quiet when it is off',
      () async {
    SharedPreferences.setMockInitialValues(const <String, Object>{});
    final provider = ThemeProvider();
    addTearDown(provider.dispose);
    await pumpEventQueue();
    for (final (theme, active, secondary) in [
      (provider.lightTheme, const Color(0xFF1F5FD0), const Color(0xFF465357)),
      (provider.darkTheme, const Color(0xFF3F83FF), const Color(0xFFA3AFB3)),
    ]) {
      final style = theme.textButtonTheme.style!;
      expect(style.foregroundColor!.resolve({}), active);
      expect(
          style.textStyle!.resolve({})!.decoration, TextDecoration.underline);
      const off = {WidgetState.disabled};
      expect(style.foregroundColor!.resolve(off), secondary);
      expect(style.textStyle!.resolve(off)!.decoration, TextDecoration.none);
      expect(style.textStyle!.resolve({})!.fontSize,
          theme.textTheme.labelLarge!.fontSize);
    }
  });
}
