import 'dart:typed_data';

import 'package:flutter/material.dart';

import '../../models/user_profile.dart';
import '../avatar_widget.dart';
import 'profile_cover_field.dart';

/// Mirrors the profile without treating the local drawing as editable media.
class ProfileEditAvatarPreview extends StatelessWidget {
  const ProfileEditAvatarPreview({
    super.key,
    required this.profile,
    required this.isArtist,
    required this.isInstitution,
    required this.diameter,
    required this.url,
    required this.localBytes,
    this.margin = 0,
  });

  final UserProfile? profile;
  final bool isArtist;
  final bool isInstitution;
  final double diameter;
  final String? url;
  final Uint8List? localBytes;
  final double margin;

  @override
  Widget build(BuildContext context) {
    final subject = ProfileCover.owner(profile,
        isArtist: isArtist, isInstitution: isInstitution);
    // The edit draft owns its current URL. Never reload a removed picture
    // from a wallet cache, or turn the preview into another navigation target.
    final portrait = AvatarWidget(
      wallet: '',
      subjectId: subject.subjectId ?? profile?.walletAddress,
      isInstitution: isInstitution,
      avatarUrl: url,
      radius: diameter / 2,
      margin: margin,
      fetchMissingAvatar: false,
      enableProfileNavigation: false,
      showStatusIndicator: false,
    );
    final bytes = localBytes;
    if (bytes == null) return portrait;
    return Image.memory(bytes,
        fit: BoxFit.cover,
        width: diameter,
        height: diameter,
        errorBuilder: (_, __, ___) => portrait);
  }
}
