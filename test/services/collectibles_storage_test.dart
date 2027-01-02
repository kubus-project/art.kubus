import 'package:art_kubus/services/collectibles_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final storage = CollectiblesStorage();

  test('absence and valid empty lists both read as empty', () async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    expect(await storage.loadSeries(), isEmpty);
    expect(await storage.loadCollectibles(), isEmpty);

    SharedPreferences.setMockInitialValues(<String, Object>{
      'collectible_series_v1': '[]',
      'collectibles_v1': '[]',
    });
    expect(await storage.loadSeries(), isEmpty);
    expect(await storage.loadCollectibles(), isEmpty);
  });

  test('an unreadable series entry fails the whole read', () async {
    SharedPreferences.setMockInitialValues(<String, Object>{
      'collectible_series_v1': '[{}, false]',
    });

    await expectLater(storage.loadSeries(), throwsA(isA<FormatException>()));
  });

  test('an unreadable collectible entry fails the whole read', () async {
    SharedPreferences.setMockInitialValues(<String, Object>{
      'collectibles_v1': '[null]',
    });

    await expectLater(
      storage.loadCollectibles(),
      throwsA(isA<FormatException>()),
    );
  });

  test('a value that is not a JSON list fails the whole read', () async {
    SharedPreferences.setMockInitialValues(<String, Object>{
      'collectible_series_v1': '{"items":[]}',
      'collectibles_v1': 'not-json',
    });

    await expectLater(storage.loadSeries(), throwsA(isA<FormatException>()));
    await expectLater(
      storage.loadCollectibles(),
      throwsA(isA<FormatException>()),
    );
  });
}
