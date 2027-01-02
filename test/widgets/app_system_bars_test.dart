import 'package:art_kubus/utils/kubus_color_roles.dart';
import 'package:art_kubus/widgets/app_system_bars.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  void answerWith(WidgetTester tester, int? level) {
    tester.binding.defaultBinaryMessenger
        .setMockMethodCallHandler(AppSystemBars.channel, (_) async => level);
    addTearDown(() => tester.binding.defaultBinaryMessenger
        .setMockMethodCallHandler(AppSystemBars.channel, null));
  }

  Future<SystemUiOverlayStyle> pump(
    WidgetTester tester,
    Brightness brightness,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        key: ValueKey<Brightness>(brightness),
        theme: ThemeData(brightness: brightness),
        builder: (_, child) => AppSystemBars(child: child!),
        home: const SizedBox.expand(),
      ),
    );
    await tester.pump();
    return tester
        .widget<AnnotatedRegion<SystemUiOverlayStyle>>(
            find.byType(AnnotatedRegion<SystemUiOverlayStyle>))
        .value;
  }

  for (final brightness in Brightness.values) {
    testWidgets('clear bars with readable icons, ${brightness.name}',
        (tester) async {
      answerWith(tester, 35);
      final style = await pump(tester, brightness);
      final icons =
          brightness == Brightness.light ? Brightness.dark : Brightness.light;
      expect(style.statusBarColor, Colors.transparent);
      expect(style.systemNavigationBarColor, Colors.transparent);
      expect(style.statusBarIconBrightness, icons);
      expect(style.systemNavigationBarIconBrightness, icons);
      expect(style.statusBarBrightness, brightness);
      expect(style.systemStatusBarContrastEnforced, isFalse);
      expect(style.systemNavigationBarContrastEnforced, isFalse);
    },
        variant: const TargetPlatformVariant(
            <TargetPlatform>{TargetPlatform.android, TargetPlatform.iOS}));
  }

  for (final level in <int?>[28, null]) {
    testWidgets('the keys keep the page ground on Android $level',
        (tester) async {
      answerWith(tester, level);
      final style = await pump(tester, Brightness.light);
      final ground =
          KubusColorRoles.of(tester.element(find.byType(SizedBox))).ground;
      expect(style.systemNavigationBarColor, ground);
    }, variant: TargetPlatformVariant.only(TargetPlatform.android));
  }
}
