import 'package:art_kubus/services/settings_service.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    SettingsService.showAnimals.value = true;
  });

  test('showAnimals defaults on and exposes the stored value as listenable',
      () async {
    var notifications = 0;
    void onChanged() => notifications++;
    SettingsService.showAnimals.addListener(onChanged);

    expect(await SettingsService.loadShowAnimals(), isTrue);
    expect(SettingsService.showAnimals.value, isTrue);

    await SettingsService.setShowAnimals(false);

    expect(SettingsService.showAnimals.value, isFalse);
    expect(notifications, 1);
    SettingsService.showAnimals.removeListener(onChanged);
  });

  test('showAnimals persists across service loads', () async {
    expect(await SettingsService.setShowAnimals(false), isTrue);
    SettingsService.showAnimals.value = true;

    expect(await SettingsService.loadShowAnimals(), isFalse);
    expect(SettingsService.showAnimals.value, isFalse);
  });
}
