import 'package:arcore_flutter_plugin/arcore_flutter_plugin.dart';
import 'package:art_kubus/l10n/app_localizations.dart';
import 'package:art_kubus/providers/spatial_capture_provider.dart';
import 'package:art_kubus/providers/spatial_library_provider.dart';
import 'package:art_kubus/screens/art/ar_screen.dart';
import 'package:art_kubus/services/ar_manager.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';

import '../support/product_surface_harness.dart';
import '../support/qa_platform_provider.dart';

/// AR is optional in the Android manifest, so the app installs on phones
/// without ARCore. Every way into AR opens [ARScreen]; this is what such a
/// phone meets there.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('a phone without ARCore fails the session start with a typed code',
      () async {
    const channel = MethodChannel('arcore_flutter_plugin_7');
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(channel, (call) async {
      if (call.method == 'init') {
        // ArCoreSessionMapping: UnavailableDeviceNotCompatibleException.
        throw PlatformException(code: 'arcore_unsupported_device');
      }
      return null;
    });
    addTearDown(() => messenger.setMockMethodCallHandler(channel, null));

    final controller = ArCoreController(id: 7);
    await expectLater(
      controller.initialize(),
      throwsA(isA<ArCoreInitializationException>()
          .having((e) => e.code, 'code', 'arcore_unsupported_device')),
    );
  });

  for (final language in ['en', 'sl']) {
    testWidgets('the AR page says AR is not available here ($language)',
        (tester) async {
      final l10n = lookupAppLocalizations(Locale(language));
      // No location plugin in a test: say that location is switched off.
      const location = MethodChannel('flutter.baseflow.com/geolocator');
      tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
          location,
          (call) async =>
              call.method == 'isLocationServiceEnabled' ? false : null);
      addTearDown(() => tester.binding.defaultBinaryMessenger
          .setMockMethodCallHandler(location, null));
      final previous = FlutterError.onError;
      await pumpProductSurface(tester,
          child: const ARScreen(),
          locale: Locale(language),
          extraProviders: [
            ChangeNotifierProvider.value(value: qaPlatformProvider()),
            ChangeNotifierProvider(create: (_) => SpatialCaptureProvider()),
            ChangeNotifierProvider(create: (_) => SpatialLibraryProvider()),
          ]);
      // Let the start-up finish: the location read gives up by itself.
      for (var i = 0; i < 60; i++) {
        await tester.pump(const Duration(seconds: 1));
      }
      // What the native view reports once the session cannot start.
      ARManager().onSessionError?.call(const ArCoreSessionError(
          code: 'arcore_unsupported_device', message: 'not compatible'));
      await tester.pump(const Duration(milliseconds: 300));
      FlutterError.onError = previous;

      expect(find.text(l10n.arErrorArcoreUnsupportedDevice), findsWidgets);
      // Nothing to retry: the phone will not grow ARCore.
      expect(find.widgetWithText(FilledButton, l10n.commonRetry), findsNothing);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump(const Duration(seconds: 1));
    });
  }
}
