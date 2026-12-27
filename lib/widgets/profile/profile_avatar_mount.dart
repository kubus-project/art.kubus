import 'package:flutter/material.dart';

import '../../utils/design_tokens.dart';
import '../../utils/kubus_color_roles.dart';
import '../avatar_widget.dart';
import '../identity/kubus_identity_avatar.dart';
import '../common/kubus_stock_icon.dart';

/// Keeps the avatar bare while adding its role mark, presence and optional
/// owner edit action in the avatar's own square.
class ProfileAvatarMount extends StatelessWidget {
  const ProfileAvatarMount({
    super.key,
    required this.radius,
    required this.child,
    this.isVerified = false,
    this.isArtist = false,
    this.isInstitution = false,
    this.castShadow = true,
    this.editLabel,
    this.onEdit,
  });

  final double radius;
  final Widget child;
  final bool isVerified;
  final bool isArtist;
  final bool isInstitution;
  final bool castShadow;
  final String? editLabel;
  final VoidCallback? onEdit;

  @override
  Widget build(BuildContext context) {
    final roles = KubusColorRoles.of(context);
    Widget avatar = DecoratedBox(
      key: const ValueKey<String>('profile-hero-avatar-mount'),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(
          AvatarWidget.shapeRadiusFor(radius: radius),
        ),
        boxShadow: !castShadow
            ? null
            : [
                BoxShadow(
                  color: Colors.black.withValues(alpha: 0.22),
                  blurRadius: 10,
                  offset: const Offset(0, 2),
                ),
              ],
      ),
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          child,
          Positioned(
            right: 0,
            bottom: 0,
            child: KubusAvatarRoleBadge(
              avatarRadius: radius,
              isArtist: isArtist,
              isInstitution: isInstitution,
              isVerified: isVerified,
            ),
          ),
        ],
      ),
    );
    final label = editLabel?.trim();
    if (onEdit != null && label != null && label.isNotEmpty) {
      avatar = Tooltip(
        message: label,
        child: Semantics(
          button: true,
          label: label,
          child: InkWell(
            onTap: onEdit,
            borderRadius: BorderRadius.circular(
              AvatarWidget.shapeRadiusFor(radius: radius),
            ),
            child: Stack(
              clipBehavior: Clip.none,
              children: [
                avatar,
                Positioned(
                  left: 0,
                  bottom: 0,
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      color: roles.active,
                      borderRadius: BorderRadius.circular(KubusRadius.xs),
                    ),
                    child: Padding(
                      padding: const EdgeInsets.all(KubusSpacing.xs),
                      child: KubusStockIcon(
                        Icons.edit_outlined,
                        size: KubusSpacing.md,
                        color: roles.onActive,
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      );
    }
    return avatar;
  }
}
