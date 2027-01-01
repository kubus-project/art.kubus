import 'package:flutter/foundation.dart';

import '../utils/avatar_media.dart';
import '../utils/creator_display_format.dart';
import '../utils/user_identity_display.dart';
import '../utils/wallet_utils.dart';
import 'promotion.dart';

/// The artist / institution / verified statements a source makes about one
/// account. A false value may be either absent or an explicit revocation;
/// [isArtistSpecified], [isInstitutionSpecified] and [isVerifiedSpecified]
/// preserve that distinction when sources are merged. A mark is never inferred
/// from a name, a handle, a wallet or the age of an account.
@immutable
class ProfileIdentityRoles {
  const ProfileIdentityRoles({
    this.isArtist = false,
    this.isInstitution = false,
    this.isVerified = false,
    bool? isArtistSpecified,
    bool? isInstitutionSpecified,
    bool? isVerifiedSpecified,
  })  : isArtistSpecified = isArtistSpecified ?? isArtist,
        isInstitutionSpecified = isInstitutionSpecified ?? isInstitution,
        isVerifiedSpecified = isVerifiedSpecified ?? isVerified;

  static const ProfileIdentityRoles none = ProfileIdentityRoles();

  final bool isArtist;
  final bool isInstitution;
  final bool isVerified;
  final bool isArtistSpecified;
  final bool isInstitutionSpecified;
  final bool isVerifiedSpecified;

  bool get hasRole => isArtist || isInstitution;
  bool get any => hasRole || isVerified;

  /// Applies [other] as a newer statement, retaining this source only for
  /// fields that [other] leaves unstated.
  ProfileIdentityRoles merge(ProfileIdentityRoles other) =>
      ProfileIdentityRoles(
        isArtist: other.isArtistSpecified ? other.isArtist : isArtist,
        isInstitution:
            other.isInstitutionSpecified ? other.isInstitution : isInstitution,
        isVerified: other.isVerifiedSpecified ? other.isVerified : isVerified,
        isArtistSpecified: isArtistSpecified || other.isArtistSpecified,
        isInstitutionSpecified:
            isInstitutionSpecified || other.isInstitutionSpecified,
        isVerifiedSpecified: isVerifiedSpecified || other.isVerifiedSpecified,
      );

  /// What an author object states, plus the author-prefixed flags a post or
  /// comment envelope may carry beside it. Bare `isArtist` on the envelope is
  /// deliberately ignored: it would not describe the author.
  factory ProfileIdentityRoles.fromAuthorPayload(
    Map<String, dynamic> author, {
    Map<String, dynamic> envelope = const <String, dynamic>{},
  }) {
    final rolesRaw = author['roles'];
    final roles = rolesRaw is Map
        ? Map<String, dynamic>.from(rolesRaw)
        : const <String, dynamic>{};
    final artistFlags = <dynamic>[
      roles['artist'],
      author['isArtist'],
      author['is_artist'],
      envelope['authorIsArtist'],
      envelope['author_is_artist'],
    ];
    final institutionFlags = <dynamic>[
      roles['institution'],
      author['isInstitution'],
      author['is_institution'],
      envelope['authorIsInstitution'],
      envelope['author_is_institution'],
    ];
    final verifiedFlags = <dynamic>[
      author['isVerified'],
      author['is_verified'],
      envelope['authorIsVerified'],
      envelope['author_is_verified'],
    ];
    return ProfileIdentityRoles(
      isArtist: artistFlags.any((value) => _parseStatedFlag(value) == true),
      isInstitution:
          institutionFlags.any((value) => _parseStatedFlag(value) == true),
      isVerified: verifiedFlags.any((value) => _parseStatedFlag(value) == true),
      isArtistSpecified:
          artistFlags.any((value) => _parseStatedFlag(value) != null),
      isInstitutionSpecified:
          institutionFlags.any((value) => _parseStatedFlag(value) != null),
      isVerifiedSpecified:
          verifiedFlags.any((value) => _parseStatedFlag(value) != null),
    );
  }

  /// What a profile row states about itself (bare keys are the account's own).
  factory ProfileIdentityRoles.fromProfileMap(Map<String, dynamic> raw) =>
      ProfileIdentityRoles.fromAuthorPayload(raw);

  @override
  bool operator ==(Object other) =>
      other is ProfileIdentityRoles &&
      other.isArtist == isArtist &&
      other.isInstitution == isInstitution &&
      other.isVerified == isVerified &&
      other.isArtistSpecified == isArtistSpecified &&
      other.isInstitutionSpecified == isInstitutionSpecified &&
      other.isVerifiedSpecified == isVerifiedSpecified;

  @override
  int get hashCode => Object.hash(
        isArtist,
        isInstitution,
        isVerified,
        isArtistSpecified,
        isInstitutionSpecified,
        isVerifiedSpecified,
      );
}

bool? _parseStatedFlag(dynamic value) {
  if (value is bool) return value;
  if (value is num) return value != 0;
  final text = value?.toString().trim().toLowerCase();
  if (text == 'true' || text == '1' || text == 'yes') return true;
  if (text == 'false' || text == '0' || text == 'no') return false;
  return null;
}

class ProfileIdentityData {
  final String label;
  final String? handle;
  final String? username;
  final String? userId;
  final String walletSeed;
  final String? avatarUrl;

  /// Role values from this source, used for the shared avatar badge. The
  /// [roleStatements] field records whether false was explicit or absent; no
  /// role is inferred from a name, handle or wallet. Artist status does not
  /// imply verification.
  final bool isArtist;
  final bool isInstitution;
  final bool isVerified;
  final ProfileIdentityRoles roleStatements;

  const ProfileIdentityData({
    required this.label,
    required this.walletSeed,
    this.handle,
    this.username,
    this.userId,
    this.avatarUrl,
    this.isArtist = false,
    this.isInstitution = false,
    this.isVerified = false,
    this.roleStatements = ProfileIdentityRoles.none,
  });

  /// Role flags from this identity source, including explicit false values.
  /// Manually constructed identities with a true role remain stated.
  ProfileIdentityRoles get statedRoles => ProfileIdentityRoles(
        isArtist: isArtist,
        isInstitution: isInstitution,
        isVerified: isVerified,
        isArtistSpecified: roleStatements.isArtistSpecified || isArtist,
        isInstitutionSpecified:
            roleStatements.isInstitutionSpecified || isInstitution,
        isVerifiedSpecified: roleStatements.isVerifiedSpecified || isVerified,
      );

  bool get hasRoleBadge => isArtist || isInstitution || isVerified;

  String? get navigationIdentifier {
    final normalizedUserId = (userId ?? '').trim();
    if (normalizedUserId.isNotEmpty) return normalizedUserId;
    final normalizedWallet = walletSeed.trim();
    if (normalizedWallet.isNotEmpty && normalizedWallet != label.trim()) {
      return normalizedWallet;
    }
    return null;
  }

  /// The best human-facing text to take avatar initials from: the display
  /// name, else the username, else the handle. A wallet (or a shortened
  /// wallet used as a placeholder label) is never an initial, so the avatar
  /// reads as a name rather than an arbitrary character such as "7". Null
  /// when nothing human is known.
  String? get avatarInitialsSource {
    final wallet = walletSeed.trim();
    for (final candidate in [label, username, handle]) {
      var text = (candidate ?? '').trim();
      if (text.startsWith('@')) text = text.substring(1).trim();
      if (text.isEmpty) continue;
      if (text == wallet || WalletUtils.looksLikeWallet(text)) continue;
      if (wallet.isNotEmpty &&
          (text.contains('\u2026') || text.contains('...')) &&
          text.codeUnitAt(0) == wallet.codeUnitAt(0)) {
        continue;
      }
      return text;
    }
    return null;
  }

  bool get canOpenProfile =>
      navigationIdentifier != null || (username ?? '').trim().isNotEmpty;

  ProfileIdentityData copyWith({
    String? label,
    String? handle,
    String? username,
    String? userId,
    String? walletSeed,
    String? avatarUrl,
    bool? isArtist,
    bool? isInstitution,
    bool? isVerified,
  }) {
    return ProfileIdentityData(
      label: label ?? this.label,
      handle: handle ?? this.handle,
      username: username ?? this.username,
      userId: userId ?? this.userId,
      walletSeed: walletSeed ?? this.walletSeed,
      avatarUrl: avatarUrl ?? this.avatarUrl,
      isArtist: isArtist ?? this.isArtist,
      isInstitution: isInstitution ?? this.isInstitution,
      isVerified: isVerified ?? this.isVerified,
      roleStatements: roleStatements,
    );
  }

  /// The account a profile row belongs to, or null where it names none. A
  /// person's drawn portrait comes from it, so one person has one portrait.
  static String? accountIdOf(Map<String, dynamic> raw) =>
      _profileAccountId(raw, _normalizeText(raw['id']));

  factory ProfileIdentityData.fromProfileMap(
    Map<String, dynamic> raw, {
    required String fallbackLabel,
    String? fallbackUserId,
  }) {
    final identity = UserIdentityDisplayUtils.fromProfileMap(raw);
    final rawId = _normalizeText(raw['id']);
    final userId = _profileAccountId(raw, rawId);
    final walletSeed = _firstNonEmpty(<dynamic>[
          raw['walletAddress'],
          raw['wallet_address'],
          raw['wallet'],
          rawId != null && WalletUtils.looksLikeWallet(rawId) ? rawId : null,
          fallbackUserId,
          userId,
        ]) ??
        '';
    final roles = ProfileIdentityRoles.fromProfileMap(raw);
    final rawLabel = identity.name.trim();
    final label = rawLabel.isEmpty || rawLabel.toLowerCase() == 'unknown artist'
        ? fallbackLabel
        : rawLabel;
    return ProfileIdentityData(
      label: label,
      handle: identity.handle,
      username: identity.username,
      userId: userId,
      walletSeed: walletSeed.trim().isEmpty ? label : walletSeed.trim(),
      // Community suggestions can still carry legacy venue logos in the
      // original avatar fields. Apply the same rule as the Home rail.
      avatarUrl: raw['entityType'] == PromotionEntityType.institution.apiValue
          ? AvatarMedia.managerPicture(raw)
          : _pickAvatarUrl(raw),
      isArtist: roles.isArtist,
      isInstitution: roles.isInstitution,
      isVerified: roles.isVerified,
      roleStatements: roles,
    );
  }

  factory ProfileIdentityData.fromValues({
    required String fallbackLabel,
    String? displayName,
    String? username,
    String? userId,
    String? wallet,
    String? avatarUrl,
    ProfileIdentityRoles roles = ProfileIdentityRoles.none,
  }) {
    final formatted = CreatorDisplayFormat.format(
      fallbackLabel: fallbackLabel,
      displayName: displayName,
      username: username,
      wallet: wallet,
    );
    final normalizedUsername = CreatorDisplayFormat.normalizeUsername(username);
    // Legacy wallet-only payloads still carry a stable linked identifier.
    // Prefer an explicit account ID whenever both identifiers are available.
    final normalizedUserId = WalletUtils.canonical(
        (userId ?? '').trim().isNotEmpty ? userId : wallet);
    final walletSeed = WalletUtils.canonical(
      (wallet ?? '').trim().isNotEmpty ? wallet : normalizedUserId,
    );
    return ProfileIdentityData(
      label: formatted.primary,
      handle: formatted.secondary,
      username: normalizedUsername,
      userId: normalizedUserId.isEmpty ? null : normalizedUserId,
      walletSeed: walletSeed.isEmpty ? formatted.primary : walletSeed,
      avatarUrl: _normalizeText(avatarUrl),
      isArtist: roles.isArtist,
      isInstitution: roles.isInstitution,
      isVerified: roles.isVerified,
      roleStatements: roles,
    );
  }

  factory ProfileIdentityData.fromIdentityPayload(
    Map<String, dynamic> json, {
    String nestedKey = 'author',
    required String fallbackLabel,
  }) {
    final nestedRaw = json[nestedKey];
    final nested = nestedRaw is Map
        ? Map<String, dynamic>.from(nestedRaw)
        : const <String, dynamic>{};

    String? pick(List<String> keys) {
      for (final source in [nested, json]) {
        for (final key in keys) {
          final value = CreatorDisplayFormat.normalizePayloadText(source[key]);
          if (value != null) return value;
        }
      }
      return null;
    }

    final authorStringWallet =
        nestedRaw is String && nestedRaw.trim().isNotEmpty
            ? nestedRaw.trim()
            : null;
    final explicitUserId = pick(const [
      'userId',
      'user_id',
      'accountId',
      'account_id',
      'authorId',
      'author_id',
    ]);
    final rawId = pick(const ['id']);
    final userId = explicitUserId ??
        (rawId != null && !WalletUtils.looksLikeWallet(rawId) ? rawId : null);
    final wallet = pick(const [
          'walletAddress',
          'wallet_address',
          'wallet',
          'authorWallet',
          'author_wallet',
          'publicKey',
          'public_key',
        ]) ??
        authorStringWallet;
    return ProfileIdentityData.fromValues(
      fallbackLabel: fallbackLabel,
      displayName: pick(const [
        'displayName',
        'display_name',
        'authorDisplayName',
        'author_display_name',
        'authorName',
        'author_name',
        'name',
      ]),
      username: pick(const ['username', 'authorUsername', 'author_username']),
      userId: userId,
      wallet: wallet ??
          (rawId != null && WalletUtils.looksLikeWallet(rawId)
              ? rawId
              : userId),
      avatarUrl: AvatarMedia.generated(nested) || AvatarMedia.generated(json)
          ? null
          : pick(const [
              'avatarUrl',
              'avatar_url',
              'avatar',
              'authorAvatar',
              'author_avatar',
              'profileImage',
              'profile_image',
            ]),
      roles: ProfileIdentityRoles.fromAuthorPayload(nested, envelope: json),
    );
  }

  factory ProfileIdentityData.fromCompactAuthor(
    Map<String, dynamic> author, {
    required String fallbackLabel,
  }) {
    return ProfileIdentityData.fromIdentityPayload(
      {'author': author},
      fallbackLabel: fallbackLabel,
    );
  }

  /// [cachedRoles] are the roles already known for this entity (for example
  /// from the user cache). A rail payload that does not state a role keeps the
  /// cached value; a stated one, including an explicit false, wins.
  factory ProfileIdentityData.fromHomeRailItem(
    HomeRailItem item, {
    required String fallbackLabel,
    ProfileIdentityRoles? cachedRoles,
  }) {
    final raw = item.raw;
    // `imageUrl` is the rail's single "best image": the avatar or logo, but
    // the cover when there is none. It may stand in for a missing explicit
    // avatar field (older payloads carried no other), never when it is the
    // cover itself, which belongs behind the mark, not in it.
    final imageUrl = _normalizeText(item.imageUrl);
    final cover = _firstNonEmpty(<dynamic>[
      raw['coverImageUrl'],
      raw['cover_image_url'],
      raw['coverImage'],
      raw['cover_image'],
      raw['coverUrl'],
      raw['cover_url'],
    ]);
    final imageAsMark = imageUrl != null && imageUrl != cover ? imageUrl : null;
    // A profile's `imageUrl` falls back to its cover when it has no avatar,
    // and a payload without explicit media fields (the 0.8.0 backend) cannot
    // say which it is. Only a URL that is evidently an avatar upload may then
    // stand in for the avatar; anything else could be the cover.
    final hasExplicitMedia = cover != null || _pickAvatarUrl(raw) != null;
    final profileImageAsMark = imageAsMark != null &&
            (hasExplicitMedia || imageAsMark.contains('/avatars/'))
        ? imageAsMark
        : null;
    if (item.entityType == PromotionEntityType.profile) {
      final subtitle = (item.subtitle ?? '').trim();
      final username = CreatorDisplayFormat.normalizeUsername(
        raw['username']?.toString() ??
            raw['handle']?.toString() ??
            (subtitle.startsWith('@') ? subtitle.substring(1) : null),
      );
      final rawId = item.id.trim();
      final userId = _profileAccountId(raw, rawId);
      return ProfileIdentityData.fromValues(
        fallbackLabel: fallbackLabel,
        displayName: item.title,
        username: username,
        userId: userId,
        wallet: item.profileTargetId ?? rawId,
        avatarUrl: AvatarMedia.generated(raw)
            ? null
            : _pickAvatarUrl(raw) ?? profileImageAsMark,
        roles: _resolveRailRoles(
          ProfileIdentityRoles.fromProfileMap(raw),
          cachedRoles,
        ),
      );
    }

    if (item.entityType == PromotionEntityType.institution) {
      final profileTargetId = item.profileTargetId;
      return ProfileIdentityData.fromValues(
        fallbackLabel: fallbackLabel,
        displayName: item.title,
        username: CreatorDisplayFormat.normalizeUsername(raw['username']),
        userId: profileTargetId,
        wallet: profileTargetId ?? item.id,
        avatarUrl: AvatarMedia.managerPicture(raw),
        // The rail item *is* an institution entity: its type states the role.
        roles: _resolveRailRoles(
          ProfileIdentityRoles.fromProfileMap(raw)
              .merge(const ProfileIdentityRoles(isInstitution: true)),
          cachedRoles,
        ),
      );
    }

    return ProfileIdentityData.fromValues(
      fallbackLabel: fallbackLabel,
      displayName: item.title,
      username: CreatorDisplayFormat.normalizeUsername(raw['username']),
      userId: item.profileTargetId,
      wallet: item.profileTargetId ?? item.id,
      avatarUrl: _pickAvatarUrl(raw),
    );
  }
}

ProfileIdentityRoles _resolveRailRoles(
  ProfileIdentityRoles fromPayload,
  ProfileIdentityRoles? cached,
) =>
    cached == null ? fromPayload : cached.merge(fromPayload);

String? _pickAvatarUrl(Map<String, dynamic> raw) {
  if (AvatarMedia.generated(raw)) return null;
  return _firstNonEmpty(<dynamic>[
    raw['avatar'],
    raw['avatarUrl'],
    raw['avatar_url'],
    raw['profileImage'],
    raw['profileImageUrl'],
    raw['profile_image_url'],
  ]);
}

// A Home link may be keyed by wallet even when the profile has a stable ID.
String? _profileAccountId(Map<String, dynamic> raw, String? rawId) =>
    _firstNonEmpty(<dynamic>[
      raw['userId'],
      raw['user_id'],
      raw['accountId'],
      raw['account_id'],
      if (!WalletUtils.looksLikeWallet(rawId)) rawId,
    ]);

String? _firstNonEmpty(List<dynamic> values) {
  for (final value in values) {
    final normalized = _normalizeText(value?.toString());
    if (normalized != null) return normalized;
  }
  return null;
}

String? _normalizeText(String? value) {
  final normalized = (value ?? '').trim();
  return normalized.isEmpty ? null : normalized;
}
