import 'package:shared_preferences/shared_preferences.dart';
import '../../../utils/programme_schedule.dart';

class GangTipDismissalStore {
  static const String _keyPrefix = 'gangTipDismissedVenueIds:';

  Future<bool> isDismissed(String venueId, DateTime localDay) async {
    final preferences = await SharedPreferences.getInstance();
    final id = venueId.trim();
    if (id.isEmpty) return false;
    return preferences
            .getStringList('$_keyPrefix${dayText(localDay)}')
            ?.contains(id) ??
        false;
  }

  Future<void> dismiss(String venueId, DateTime localDay) async {
    final id = venueId.trim();
    if (id.isEmpty) return;
    final preferences = await SharedPreferences.getInstance();
    final key = '$_keyPrefix${dayText(localDay)}';
    final venues = <String>{
      ...?preferences.getStringList(key),
    };
    venues.add(id);
    await preferences.setStringList(key, venues.toList()..sort());
  }
}
