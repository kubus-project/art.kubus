import 'package:shared_preferences/shared_preferences.dart';

/// Device alerts default to enabled if local storage cannot be read.
Future<bool> isDeviceNotificationEnabled({
  Future<SharedPreferences> Function()? loadPreferences,
}) async {
  try {
    final preferences =
        await (loadPreferences ?? SharedPreferences.getInstance)();
    return preferences.getBool('pushNotifications') != false;
  } catch (_) {
    return true;
  }
}
