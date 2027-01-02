import 'dart:convert';

class ConversationMemberProfile {
  final String? userId;
  final String wallet;
  final String? username;
  final String? displayName;
  final String? avatarUrl;

  const ConversationMemberProfile({
    required this.wallet,
    this.userId,
    this.username,
    this.displayName,
    this.avatarUrl,
  });

  factory ConversationMemberProfile.fromJson(Map<String, dynamic> map) {
    final wallet =
        ((map['wallet'] ?? map['wallet_address'] ?? map['walletAddress']) ?? '')
            .toString();
    final userId = ((map['userId'] ?? map['user_id']) ?? '').toString().trim();
    final displayName = map['displayName'] as String? ??
        map['display_name'] as String? ??
        map['name'] as String? ??
        (wallet.isNotEmpty ? wallet : null);
    final avatar = map['avatarUrl'] as String? ?? map['avatar_url'] as String?;
    return ConversationMemberProfile(
      userId: userId.isEmpty ? null : userId,
      wallet: wallet,
      username: map['username'] as String?,
      displayName: displayName,
      avatarUrl: avatar,
    );
  }
}

class Conversation {
  final String id;
  final String? title;
  final String? rawTitle;
  final bool isGroup;
  final String? createdBy;
  final String? createdByUserId;
  final DateTime? lastMessageAt;
  final String? lastMessage;
  final String? displayAvatar;
  final List<String> memberWallets;
  final List<String> memberUserIds;
  final List<ConversationMemberProfile> memberProfiles;
  final int memberCount;
  final ConversationMemberProfile? counterpartProfile;

  Conversation({
    required this.id,
    this.title,
    this.rawTitle,
    this.isGroup = false,
    this.createdBy,
    this.createdByUserId,
    this.lastMessageAt,
    this.lastMessage,
    this.displayAvatar,
    this.memberWallets = const [],
    this.memberUserIds = const [],
    this.memberProfiles = const [],
    this.memberCount = 0,
    this.counterpartProfile,
  });

  /// The same conversation under another [title], or with another last message
  /// ([preview], whose words and time may both be nothing).
  Conversation copyWith({
    String? title,
    ({String? words, DateTime? at})? preview,
  }) =>
      Conversation(
        id: id,
        title: title ?? this.title,
        rawTitle: title ?? rawTitle,
        isGroup: isGroup,
        createdBy: createdBy,
        createdByUserId: createdByUserId,
        lastMessageAt: preview == null ? lastMessageAt : preview.at,
        lastMessage: preview == null ? lastMessage : preview.words,
        displayAvatar: displayAvatar,
        memberWallets: memberWallets,
        memberUserIds: memberUserIds,
        memberProfiles: memberProfiles,
        memberCount: memberCount,
        counterpartProfile: counterpartProfile,
      );

  factory Conversation.fromJson(Map<String, dynamic> j) {
    DateTime? parseDate(dynamic value) {
      if (value == null) return null;
      if (value is DateTime) return value;
      try {
        return DateTime.parse(value.toString());
      } catch (_) {
        return null;
      }
    }

    List<String> parseWallets(dynamic value) {
      if (value == null) return <String>[];
      if (value is List) {
        return value
            .map((e) => (e ?? '').toString())
            .where((e) => e.isNotEmpty)
            .toList();
      }
      if (value is String && value.isNotEmpty) {
        try {
          final parsed = jsonDecode(value);
          if (parsed is List) {
            return parsed
                .map((e) => (e ?? '').toString())
                .where((e) => e.isNotEmpty)
                .toList();
          }
        } catch (_) {
          // Malformed legacy member JSON is ignored in favor of other fields.
        }
      }
      return <String>[];
    }

    Map<String, dynamic>? castToMap(dynamic value) {
      if (value is Map<String, dynamic>) return value;
      if (value is Map) {
        return value.map(
            (key, val) => MapEntry(key == null ? '' : key.toString(), val));
      }
      return null;
    }

    List<ConversationMemberProfile> parseProfiles(dynamic value) {
      if (value == null) return <ConversationMemberProfile>[];
      if (value is List) {
        return value
            .map(castToMap)
            .whereType<Map<String, dynamic>>()
            .map(ConversationMemberProfile.fromJson)
            .where((profile) =>
                profile.wallet.isNotEmpty || profile.userId != null)
            .toList();
      }
      if (value is String && value.isNotEmpty) {
        try {
          final parsed = jsonDecode(value);
          if (parsed is List) {
            return parsed
                .map(castToMap)
                .whereType<Map<String, dynamic>>()
                .map(ConversationMemberProfile.fromJson)
                .where((profile) =>
                    profile.wallet.isNotEmpty || profile.userId != null)
                .toList();
          }
        } catch (_) {
          // Malformed legacy profile JSON is ignored in favor of other fields.
        }
      }
      return <ConversationMemberProfile>[];
    }

    ConversationMemberProfile? parseCounterpart(dynamic value) {
      if (value == null) return null;
      final asMap = castToMap(value);
      if (asMap != null) {
        final profile = ConversationMemberProfile.fromJson(asMap);
        return profile.wallet.isNotEmpty || profile.userId != null
            ? profile
            : null;
      }
      if (value is String && value.isNotEmpty) {
        try {
          final parsed = jsonDecode(value);
          final parsedMap = castToMap(parsed);
          if (parsedMap != null) {
            final profile = ConversationMemberProfile.fromJson(parsedMap);
            return profile.wallet.isNotEmpty || profile.userId != null
                ? profile
                : null;
          }
        } catch (_) {
          // Malformed legacy profile JSON leaves this optional profile absent.
        }
      }
      return null;
    }

    int parseMemberCount(dynamic value, int fallback) {
      if (value is int) return value;
      if (value is String) return int.tryParse(value) ?? fallback;
      return fallback;
    }

    bool parseBool(dynamic value, {bool fallback = false}) {
      if (value is bool) return value;
      if (value is num) return value != 0;
      if (value is String) {
        final lower = value.trim().toLowerCase();
        if (lower.isEmpty) return fallback;
        if (lower == 'true' || lower == '1' || lower == 'yes' || lower == 'y') {
          return true;
        }
        if (lower == 'false' || lower == '0' || lower == 'no' || lower == 'n') {
          return false;
        }
      }
      return fallback;
    }

    final rawTitle = (j['raw_title'] ?? j['rawTitle']) as String?;
    final resolvedTitle =
        (j['resolved_title'] ?? j['resolvedTitle'] ?? j['title']) as String?;
    final memberWallets =
        parseWallets(j['memberWallets'] ?? j['member_wallets']);
    final memberProfiles =
        parseProfiles(j['memberProfiles'] ?? j['member_profiles']);
    final explicitMemberUserIds =
        parseWallets(j['memberUserIds'] ?? j['member_user_ids']);
    final memberUserIds = explicitMemberUserIds.isNotEmpty
        ? explicitMemberUserIds.toSet().toList()
        : memberProfiles
            .map((profile) => profile.userId)
            .whereType<String>()
            .toSet()
            .toList();
    final counterpart =
        parseCounterpart(j['counterpartProfile'] ?? j['counterpart_profile']);
    final memberCountRaw = parseMemberCount(
        j['memberCount'] ?? j['member_count'], memberProfiles.length);
    final memberCount = memberCountRaw == 0 && memberWallets.isNotEmpty
        ? memberWallets.length
        : memberCountRaw;
    final avatarCandidate = (j['display_avatar'] ??
        j['displayAvatar'] ??
        j['avatar'] ??
        j['avatar_url']) as String?;
    final effectiveAvatar = avatarCandidate ?? counterpart?.avatarUrl;
    final isGroup =
        parseBool(j['isGroup'] ?? j['is_group'], fallback: memberCount >= 3);

    return Conversation(
      id: j['id'] as String,
      title: resolvedTitle ?? rawTitle,
      rawTitle: rawTitle,
      isGroup: isGroup,
      createdBy: (j['createdBy'] ?? j['created_by']) as String?,
      createdByUserId:
          (j['createdByUserId'] ?? j['created_by_user_id'])?.toString(),
      lastMessageAt: parseDate(j['lastMessageAt'] ?? j['last_message_at']),
      lastMessage: (j['lastMessage'] ?? j['last_message']) as String?,
      displayAvatar: effectiveAvatar,
      memberWallets: memberWallets,
      memberUserIds: memberUserIds,
      memberProfiles: memberProfiles,
      memberCount: memberCount,
      counterpartProfile: counterpart,
    );
  }
}
