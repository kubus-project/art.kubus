import 'package:art_kubus/providers/themeprovider.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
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

  testWidgets('a control is as large in a desktop browser as on a phone',
      (tester) async {
    SharedPreferences.setMockInitialValues(const <String, Object>{});
    final provider = ThemeProvider();
    addTearDown(provider.dispose);
    await tester.pumpWidget(MaterialApp(
      theme: provider.lightTheme,
      home: Material(
        child: Column(children: [
          IconButton(onPressed: () {}, icon: const Icon(Icons.add)),
          const TextField(key: Key('plain')),
          const TextField(
              key: Key('icon'),
              decoration: InputDecoration(prefixIcon: Icon(Icons.add))),
        ]),
      ),
    ));
    expect(tester.getSize(find.byType(IconButton)), const Size(48, 48));
    expect(tester.getSize(find.byKey(const Key('plain'))).height,
        tester.getSize(find.byKey(const Key('icon'))).height);
  }, variant: TargetPlatformVariant.all());

  testWidgets('what is typed and what a menu says is set without tracking',
      (tester) async {
    SharedPreferences.setMockInitialValues(const <String, Object>{});
    final provider = ThemeProvider();
    addTearDown(provider.dispose);
    await tester.pumpWidget(MaterialApp(
      theme: provider.lightTheme,
      home: Material(
        child: TextField(controller: TextEditingController(text: 'studio08')),
      ),
    ));
    expect(
        tester
            .widget<EditableText>(find.byType(EditableText))
            .style
            .letterSpacing,
        0);
    final words = Theme.of(tester.element(find.byType(TextField))).textTheme;
    for (final style in [words.bodyMedium, words.bodySmall, words.labelLarge]) {
      expect(style!.letterSpacing, 0);
    }
  });

  testWidgets('a menu is the page ground in an ink frame, in control words',
      (tester) async {
    SharedPreferences.setMockInitialValues(const <String, Object>{});
    final provider = ThemeProvider();
    addTearDown(provider.dispose);
    await tester.pumpWidget(MaterialApp(
      theme: provider.lightTheme,
      home: Scaffold(
        body: PopupMenuButton<int>(
          itemBuilder: (_) => const [
            PopupMenuItem(value: 0, child: Text('Members')),
          ],
        ),
      ),
    ));
    await tester.tap(find.byType(PopupMenuButton<int>));
    await tester.pumpAndSettle();
    final words =
        tester.renderObject<RenderParagraph>(find.text('Members')).text.style!;
    expect(words.fontSize, 17);
    expect(words.fontWeight, FontWeight.w800);
    expect(words.letterSpacing, 0);
    final theme = provider.lightTheme;
    expect(theme.popupMenuTheme.color, theme.scaffoldBackgroundColor);
    final frame = theme.popupMenuTheme.shape! as RoundedRectangleBorder;
    expect(frame.side.width, 2);
    // The wallet's More is Flutter's other kind of menu.
    expect(theme.menuTheme.style!.backgroundColor!.resolve({}),
        theme.popupMenuTheme.color);
    expect(theme.menuTheme.style!.shape!.resolve({}), frame);
    expect(theme.menuButtonTheme.style!.textStyle!.resolve({})!.fontSize, 17);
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
      expect(style.textStyle!.resolve({})!.fontWeight, FontWeight.w800,
          reason: 'as bold as every link of the family');
    }
  });

  test('a filled button that cannot be pressed stands on the offset', () async {
    SharedPreferences.setMockInitialValues(const <String, Object>{});
    final provider = ThemeProvider();
    addTearDown(provider.dispose);
    await pumpEventQueue();
    for (final (theme, offset, words) in [
      (provider.lightTheme, const Color(0xFFC9CEC7), const Color(0xFF465357)),
      (provider.darkTheme, const Color(0xFF3A4447), const Color(0xFFEAECE7)),
    ]) {
      for (final style in [
        theme.filledButtonTheme.style!,
        theme.elevatedButtonTheme.style!,
      ]) {
        const off = {WidgetState.disabled};
        expect(style.backgroundColor!.resolve(off), offset);
        expect(style.foregroundColor!.resolve(off), words);
        expect(style.backgroundColor!.resolve({}), isNot(offset));
      }
    }
  });
}
