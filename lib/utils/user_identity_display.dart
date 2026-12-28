import 'package:flutter/foundation.dart';

import 'creator_display_format.dart';
import 'profile_handle.dart';

@immutable
class UserIdentityDisplay {
  const UserIdentityDisplay({
    required this.name,
    required this.username,
  });

  /// Human display name (never a wallet address).
  final String name;

  /// Username handle without '@' (never a wallet address).
  final String? username;

  String? get handle {
    return ProfileHandle.normalize(username);
  }
}

class UserIdentityDisplayUtils {
  const UserIdentityDisplayUtils._();

  static UserIdentityDisplay fromProfileMap(Map<String, dynamic> raw) {
    final displayName = CreatorDisplayFormat.normalizeDisplayName(
      raw['displayName'] ??
          raw['display_name'] ??
          raw['name'] ??
          raw['fullName'] ??
          raw['full_name'],
    );

    final rawUsername =
        raw['username'] ?? raw['handle'] ?? raw['userName'] ?? raw['user_name'];
    // Keep an explicit handle's case and accents. Multi-word creator labels
    // still use the conservative normalization for imported summaries.
    final handle = ProfileHandle.parse(rawUsername?.toString())?.value;
    final username = handle != null && !handle.contains(RegExp(r'\s'))
        ? handle
        : CreatorDisplayFormat.normalizeUsername(rawUsername);

    if (displayName.isNotEmpty) {
      // Do not derive usernames. Only show a handle when explicitly present.
      return UserIdentityDisplay(
        name: displayName,
        username: username,
      );
    }

    if (username != null && ProfileHandle.isPresentable(username)) {
      // If we only have a username, show it as the primary label too.
      return UserIdentityDisplay(
        name: username,
        username: username,
      );
    }

    return const UserIdentityDisplay(name: 'Unknown artist', username: null);
  }

  static UserIdentityDisplay fromCreatorMap(Map<String, dynamic> raw) {
    // Creator summaries often use different keys (id/wallet/displayName/username).
    return fromProfileMap(raw);
  }
  // Intentionally no derived username helpers.
}
