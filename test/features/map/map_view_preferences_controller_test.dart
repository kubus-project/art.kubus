import 'package:art_kubus/config/config.dart';
import 'package:art_kubus/features/map/controller/map_view_preferences_controller.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('MapViewPreferencesController', () {
    test(
      'opens isometric even when an older page saved a flat camera',
      () async {
        SharedPreferences.setMockInitialValues(<String, Object>{
          'map_travel_mode_enabled_v1': true,
          PreferenceKeys.mapIsometricViewEnabledV1: false,
        });

        final controller = MapViewPreferencesController();
        final prefs = await controller.load();

        expect(prefs.isometricViewEnabled, isTrue);
        expect(controller.hasLoaded, isTrue);
      },
    );

    test('the flat toggle is local to this map and survives style reload',
        () async {
      SharedPreferences.setMockInitialValues(<String, Object>{});
      final controller = MapViewPreferencesController();
      await controller.load();

      await controller.setIsometric(false);
      expect((await controller.load()).isometricViewEnabled, isFalse);
      expect((await MapViewPreferencesController().load()).isometricViewEnabled,
          isTrue);
    });
  });
}
