import '../models/profile_identity_data.dart';
import '../services/backend_api_service.dart';
import '../utils/community_search_results.dart';

/// A person an invitation field offers.
typedef InviteSuggestion = ({
  String username,
  String? accountId,
  String? displayName,
  String? avatarUrl,
});

/// People for what stands in an invitation field: the quick suggestions, or
/// the full search when those know nobody.
Future<List<InviteSuggestion>> inviteSuggestions(
  BackendApiService api,
  String query,
) async {
  final quick = await api.getSearchSuggestions(query: query, limit: 10);
  final found = _people(quick.where((row) => const {'', 'profile', 'profiles'}
      .contains((row['type'] ?? '').toString().toLowerCase())));
  if (found.isNotEmpty) return found;
  return _people(communitySearchRows(
    await api.search(query: query, type: 'profiles', limit: 8),
    'profiles',
  ));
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
