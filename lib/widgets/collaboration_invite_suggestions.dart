import 'package:flutter/foundation.dart';

import '../models/profile_identity_data.dart';
import '../services/backend_api_service.dart';

/// A person an invitation field offers.
typedef InviteSuggestion = ({
  String username,
  String? accountId,
  String? displayName,
  String? avatarUrl,
});

/// People for what stands in an invitation field: the quick suggestions, or
/// the full search when those know nobody. Null when that did not load.
Future<List<InviteSuggestion>?> inviteSuggestions(
  BackendApiService api,
  String query,
) async {
  final quick = await api.getSearchSuggestions(query: query, limit: 10);
  final found = _people(quick.where((row) => const {'', 'profile', 'profiles'}
      .contains((row['type'] ?? '').toString().toLowerCase())));
  if (found.isNotEmpty) return found;
  try {
    return _people(await api.searchProfiles(query, limit: 8));
  } catch (e) {
    debugPrint('Invite search failed: $e');
    return null;
  }
}

List<InviteSuggestion> _people(Iterable<Map<String, dynamic>> rows) {
  String? first(Map<String, dynamic> row, List<String> keys) {
    for (final key in keys) {
      final text = (row[key] ?? '').toString().trim();
      if (text.isNotEmpty) return text;
    }
    return null;
  }

  return [
    for (final row in rows)
      if (first(row, const ['username', 'text', 'label']) case final name?)
        (
          username: name,
          accountId: ProfileIdentityData.accountIdOf(row),
          displayName: first(row, const [
            'displayName',
            'display_name',
            'subtitle',
            'secondaryText',
            'secondary_text',
          ]),
          avatarUrl: first(row, const [
            'avatarUrl',
            'avatar_url',
            'avatar',
            'imageUrl',
            'image_url',
            'icon',
          ]),
        ),
  ].take(8).toList(growable: false);
}
