import 'package:flutter/material.dart';

import '../../l10n/app_localizations.dart';
import '../../models/profile_identity_data.dart';
import '../../utils/avatar_media.dart';
import '../avatar_widget.dart';
import '../common/kubus_cached_image.dart';
import '../../utils/media_url_resolver.dart';
import '../identity/kubus_identity_avatar.dart';
import 'kubus_search_result.dart';

/// Canonical identity portrait for profile, author, and institution results.
/// Editorial preview media remains the caller's choice and is not substituted
/// for an identity portrait.
class KubusSearchResultPortrait extends StatelessWidget {
  const KubusSearchResultPortrait({
    super.key,
    required this.result,
    required this.size,
    this.flat = false,
  });

  final KubusSearchResult result;
  final double size;
  final bool flat;

  static ProfileIdentityData? identityFor(
    KubusSearchResult result, {
    String? fallbackLabel,
  }) {
    if (result.kind == KubusSearchResultKind.institution) {
      final institutionId = (result.subjectId ?? result.id ?? '').trim();
      if (institutionId.isEmpty) return null;
      return ProfileIdentityData.fromValues(
        fallbackLabel: result.label,
        displayName: result.label,
        userId: institutionId,
        avatarUrl: AvatarMedia.managerPicture(result.data),
        roles: const ProfileIdentityRoles(isInstitution: true),
      );
    }
    if (result.kind != KubusSearchResultKind.profile &&
        result.kind != KubusSearchResultKind.post) {
      return null;
    }

    final userId = result.dataString(const [
          'userId',
          'user_id',
          'profileId',
          'profile_id',
          'authorId',
          'author_id',
        ]) ??
        result.authorUserId;
    final avatar = AvatarMedia.generated(result.data) ? null : result.avatarUrl;
    final displayName = result.kind == KubusSearchResultKind.post
        ? (result.authorName?.trim().isNotEmpty == true
            ? result.authorName!.trim()
            : (fallbackLabel ?? 'Post'))
        : result.label;
    return ProfileIdentityData.fromValues(
      fallbackLabel: displayName,
      displayName: displayName,
      userId: userId ??
          (result.kind == KubusSearchResultKind.profile ? result.id : null),
      wallet: result.walletSeed,
      avatarUrl: avatar,
      roles: result.authorRoles,
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final postFallback = l10n?.commonPost ?? 'Post';
    final identity = identityFor(
      result,
      fallbackLabel: result.kind == KubusSearchResultKind.post
          ? postFallback
          : result.label,
    );
    if (identity == null) {
      return SizedBox.square(dimension: size);
    }
    final radius = size / 2;
    final cornerRadiusFactor =
        flat ? 0.0 : AvatarWidget.defaultCornerRadiusFactor;
    if (result.kind == KubusSearchResultKind.institution) {
      final portrait = KubusIdentityAvatar.forInstitution(
        identity,
        institutionId: identity.userId!,
        radius: radius,
        cornerRadiusFactor: cornerRadiusFactor,
        showRoleBadge: false,
      );
      final media = MediaUrlResolver.resolveDisplayUrl(result.previewImageUrl,
          maxWidth: 256);
      if (identity.avatarUrl != null ||
          media == null ||
          media.isEmpty ||
          AvatarMedia.isSystemPicture(media) ||
          (AvatarMedia.generated(result.data) &&
              result.previewImageUrl == result.avatarUrl)) {
        return portrait;
      }
      return KubusCachedImage(
        imageUrl: media,
        width: size,
        height: size,
        fit: BoxFit.cover,
        placeholderBuilder: (_) => portrait,
        errorBuilder: (_, __, ___) => portrait,
      );
    }
    // Display labels are never identity or cache keys, even for an
    // anonymous result where the general display seed would be its name.
    final wallet = result.walletSeed?.trim() ?? '';
    final displayName = result.kind == KubusSearchResultKind.post
        ? (result.authorName?.trim().isNotEmpty == true
            ? result.authorName!.trim()
            : postFallback)
        : result.label;
    return KubusIdentityAvatar(
      wallet: wallet,
      subjectId: identity.userId,
      displayName: displayName,
      avatarUrl: identity.avatarUrl,
      isArtist: identity.isArtist,
      isInstitution: identity.isInstitution,
      isVerified: identity.isVerified,
      radius: radius,
      fetchMissingAvatar:
          !AvatarMedia.generated(result.data) && wallet.isNotEmpty,
      allowFabricatedFallback: true,
      enableProfileNavigation: false,
      showStatusIndicator: false,
      speakInitials: !flat,
      cornerRadiusFactor: cornerRadiusFactor,
    );
  }
}
