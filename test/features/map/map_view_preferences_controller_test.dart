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
      },
    );

    test('restore repaints for its owner, tilted while walking', () async {
      Future<List<bool>> restored({
        required bool ownerActive,
        required bool walking,
      }) async {
        final repaints = <bool>[];
        final controller = MapViewPreferencesController(
          ownerActive: () => ownerActive,
          walking: () => walking,
          repaint: repaints.add,
        );
        await controller.setIsometric(false);
        final preferences = await controller.restore();
        expect(preferences.isometricViewEnabled, isFalse);
        return repaints;
      }

      expect(await restored(ownerActive: true, walking: false), <bool>[false]);
      expect(await restored(ownerActive: true, walking: true), <bool>[true]);
      expect(await restored(ownerActive: false, walking: true), isEmpty);
    });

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
