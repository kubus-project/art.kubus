import 'package:flutter/material.dart';

import '../../utils/design_tokens.dart';
import '../../utils/kubus_color_roles.dart';
import '../../utils/kubus_family_tokens.dart';
import '../avatar_widget.dart';
import '../common/kubus_cached_image.dart';
import '../detail/profile_identity_block.dart';
import '../glass_components.dart';
import '../identity/kubus_identity_avatar.dart';
import 'profile_cover_field.dart';

export 'profile_cover_field.dart' show ProfileCover;

/// The canonical profile hero: cover, overlapping avatar, shared identity block
/// and relationship actions composed as **one** identity system.
///
/// Before this, every profile surface stacked a cover, then a detached avatar,
/// then a detached name, then a detached description, then a row of buttons —
/// five unrelated bands that happened to be about the same person. The cover is
/// now the identity canvas it was always meant to be, and the artist or
/// institution can make it their own by uploading one image.
///
/// ## Composition contract
/// * The cover fills the hero's upper region: the account's own image where
///   there is one, the authored [ProfileCoverField] role field where there is
///   not. An image-less profile is still a designed surface.
/// * The avatar overlaps the cover's lower edge. It is a constant size, so the
///   overlap is a constant too and cannot drift with text scale.
/// * Identity uses restrained contextual glass over the cover. On mobile its
///   dark surface and light foreground remain invariant across app themes.
/// * The name and full handle stay in the shared identity block. Desktop keeps
///   adjacent role and verification badges; mobile carries both in the single
///   lower-right avatar badge.
/// * Relationship and owner actions belong to the same composition. Wide
///   layouts place them beside the identity; phone layouts give them a
///   full-width run immediately below the avatar/identity group, so they do
///   not compete with the narrow text measure.
/// * The role is said once. Desktop shows role badges beside the name; mobile
///   uses the avatar badge and does not repeat roles in the identity plate.
///   The role eyebrow is reserved for an account without a role badge.
/// * The avatar overlaps the cover. On ordinary phone widths the shared
///   identity block wraps beside it, and actions follow below the group.
/// * The avatar is mounted bare: its own shape plus a soft neutral shadow for
///   contrast over a photograph, no second frame around an already-shaped
///   mark.
///
/// Identity text grows. Only the avatar is positioned over the cover; the
/// identity and actions remain in normal flow and grow down with text scale.
class ProfileIdentityHero extends StatelessWidget {
  const ProfileIdentityHero({
    super.key,
    required this.displayName,
    required this.avatar,
    required this.isArtist,
    required this.isInstitution,
    required this.avatarRadius,
    this.handle,
    this.isVerified = false,
    this.coverImageUrl,
    this.coverSemanticLabel,
    this.coverSubjectId,
    this.roleLabel,
    this.avatarEditLabel,
    this.onAvatarEdit,
    this.actions,
    this.identityStatus,
    this.density = ProfileIdentityDensity.compact,
    this.nameStyle,
    this.venueLayout = false,
    this.coverOverlay,
    this.boardLayout = false,
    this.summary,
    this.actionsUnderAvatar = false,
    this.details,
    this.desktopIdentityGap = KubusSpacing.xxl,
    this.desktopBoardComposition = false,
    this.desktopBoardContent,
    this.desktopBoardHeaderActions,
    this.desktopBoardRowGap = KubusSpacing.xl,
    this.publicDesktopPane = false,
  });

  /// Public venues keep the identity and disclosure clear of the cover.
  final bool venueLayout;
  final Widget? coverOverlay;

  final String displayName;

  /// The account's avatar or logo, already sized to [avatarRadius] by the
  /// caller: the hero mounts it, it does not construct it, so each surface
  /// keeps its own hero tag and navigation behaviour.
  final Widget avatar;

  /// The raw stored username. [ProfileIdentityBlock] normalises it and gives
  /// it a dedicated line — a valid public handle is never truncated to keep
  /// the plate on one row.
  final String? handle;

  final bool isVerified;
  final bool isArtist;
  final bool isInstitution;

  /// The account's own cover. Null, empty or failed falls back to the role
  /// field.
  final String? coverImageUrl;

  /// Public entity media is content, so a public profile passes a label.
  final String? coverSemanticLabel;

  /// Stable id for the fallback on a cover-led hero such as a venue page.
  final String? coverSubjectId;

  /// The role as a word above the name, for an account whose role is not
  /// already carried by a badge. Ignored for artists and institutions: their
  /// [ProfileIdentityBlock] badge is the one public role indicator.
  final String? roleLabel;

  /// Optional owner action. The avatar remains unchanged for public visitors.
  final String? avatarEditLabel;
  final VoidCallback? onAvatarEdit;

  /// Follow / Message. Normally [ProfileRelationshipActions].
  final Widget? actions;

  /// Genuinely useful identity status that coexists with the name (a public
  /// place, a programme state). Not activity or join date: those are
  /// secondary and belong under the practice.
  final Widget? identityStatus;

  final ProfileIdentityDensity density;
  final TextStyle? nameStyle;

  /// The frozen profile boards use a compact avatar and identity row, followed
  /// by summary data and actions. Other hero consumers keep the cover-led
  /// composition.
  final bool boardLayout;
  final Widget? summary;
  final bool actionsUnderAvatar;
  final Widget? details;
  final double desktopIdentityGap;
  final bool desktopBoardComposition;
  final Widget? desktopBoardContent;
  final Widget? desktopBoardHeaderActions;
  final double desktopBoardRowGap;
  final bool publicDesktopPane;

  final double avatarRadius;

  /// Cover height with and without the account's own image. A role field is a
  /// signal, not a photograph, so it does not need the same band.
  static const double coverHeightWithImage = 232;
  static const double coverHeightWithoutImage = 168;

  /// How far the plate and avatar climb into the cover.
  static const double plateOverlap = 34;

  /// Above this available width the actions share the plate's row.
  static const double actionsBesideIdentityWidth = 680;

  /// Below this exceptionally narrow width, the avatar sits above the plate.
  /// Ordinary phones keep the avatar beside a wrapping identity block.
  static const double avatarAbovePlateWidth = 256;

  /// Width reserved for the actions when they sit beside the identity: wide
  /// enough that Follow and Message share one row (the actions stack below
  /// their own 260 px breakpoint).
  static const double actionsColumnWidth = 288;

  /// Widest the identity plate grows beside the avatar. It shrinks to its
  /// content below this; a longer name or handle wraps inside it.
  static const double plateMaxWidth = 520;

  @override
  Widget build(BuildContext context) {
    final roles = KubusColorRoles.of(context);
    final media = ProfileCover(
      subjectId: coverSubjectId,
      imageUrl: coverImageUrl,
      isArtist: isArtist,
      isInstitution: isInstitution,
    );
    final coverHeight =
        media.hasImage ? coverHeightWithImage : coverHeightWithoutImage;
    final accent = media.accentFor(roles);

    return LayoutBuilder(
      builder: (context, constraints) {
        final width = constraints.maxWidth;
        if (boardLayout) {
          final avatarMount = ProfileAvatarMount(
            radius: avatarRadius,
            isVerified: isVerified,
            isArtist: isArtist,
            isInstitution: isInstitution,
            editLabel: onAvatarEdit == null ? null : avatarEditLabel,
            onEdit: onAvatarEdit,
            child: avatar,
          );
          final identityBlock = _IdentityContent(
            accent: accent,
            displayName: displayName,
            handle: handle,
            // The avatar badge carries the combined role and verification
            // semantics once on mobile boards.
            isVerified: false,
            showRoleBadges: false,
            isArtist: isArtist,
            isInstitution: isInstitution,
            roleLabel: roleLabel,
            identityStatus: identityStatus,
            density: density,
            nameStyle: nameStyle,
            boardLayout: true,
            boardRoleGap:
                desktopBoardComposition ? KubusSpacing.sm : KubusSpacing.xs,
            showHandle: !desktopBoardComposition && !publicDesktopPane,
          );
          if (width >= 760 && desktopBoardComposition) {
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const SizedBox(width: 380),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Expanded(child: identityBlock),
                              if (desktopBoardHeaderActions != null) ...[
                                const SizedBox(width: KubusSpacing.md),
                                desktopBoardHeaderActions!,
                              ],
                            ],
                          ),
                          if (details != null) ...[
                            const SizedBox(height: KubusSpacing.md),
                            details!,
                          ],
                        ],
                      ),
                    ),
                  ],
                ),
                SizedBox(height: desktopBoardRowGap),
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const SizedBox(width: 35),
                    SizedBox(
                      width: avatarRadius * 2,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          avatarMount,
                          if (actions != null) ...[
                            const SizedBox(height: KubusSpacing.md),
                            actions!,
                          ],
                        ],
                      ),
                    ),
                    SizedBox(width: desktopIdentityGap - 35),
                    if (desktopBoardContent != null)
                      Expanded(child: desktopBoardContent!),
                  ],
                ),
              ],
            );
          }
          if (publicDesktopPane) {
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    avatarMount,
                    const SizedBox(width: 14),
                    Expanded(
                      child: Padding(
                        padding: const EdgeInsets.only(top: 12),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            identityBlock,
                            if (summary != null) ...[
                              const SizedBox(height: KubusSpacing.sm),
                              summary!,
                            ],
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
                if (actions != null) ...[
                  const SizedBox(height: KubusSpacing.md + KubusSpacing.xs),
                  actions!,
                ],
                if (details != null) ...[
                  const SizedBox(height: KubusSpacing.lg - KubusSpacing.xs),
                  details!,
                ],
              ],
            );
          }
          if (width >= 760) {
            return Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                SizedBox(
                  width: avatarRadius * 2,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      avatarMount,
                      if (actionsUnderAvatar && actions != null) ...[
                        const SizedBox(height: KubusSpacing.md),
                        actions!,
                      ],
                    ],
                  ),
                ),
                SizedBox(width: desktopIdentityGap),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      identityBlock,
                      if (details != null) ...[
                        const SizedBox(height: KubusSpacing.lg),
                        details!,
                      ],
                      if (summary != null) ...[
                        const SizedBox(height: KubusSpacing.lg),
                        summary!,
                      ],
                      if (!actionsUnderAvatar && actions != null) ...[
                        const SizedBox(height: KubusSpacing.md),
                        actions!,
                      ],
                    ],
                  ),
                ),
              ],
            );
          }
          // Beside the picture, large type would break a name inside its words.
          final stacked = MediaQuery.textScalerOf(context).scale(1) >= 1.5;
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (stacked) ...[
                Align(
                  alignment: AlignmentDirectional.centerStart,
                  child: avatarMount,
                ),
                const SizedBox(height: KubusSpacing.md),
                identityBlock,
              ] else
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    avatarMount,
                    const SizedBox(width: KubusSpacing.md),
                    Expanded(child: identityBlock),
                  ],
                ),
              if (summary != null) ...[
                const SizedBox(height: KubusSpacing.sm),
                summary!,
              ],
              if (actions != null) ...[
                const SizedBox(height: KubusSpacing.md),
                actions!,
              ],
              if (details != null) ...[
                const SizedBox(height: KubusSpacing.lg),
                details!,
              ],
            ],
          );
        }
        final splitVenue = venueLayout && width >= KubusGrid.tabletFrom;
        final gap = KubusGrid.forWidth(width).gap;
        final identityWidth = splitVenue ? (width - gap) / 2 : width;
        final avatarBesidePlate = identityWidth >= avatarAbovePlateWidth;
        final actionsBeside =
            actions != null && identityWidth >= actionsBesideIdentityWidth;
        final mobile = width < actionsBesideIdentityWidth;
        final identityContent = _IdentityContent(
          accent: accent,
          displayName: displayName,
          handle: handle,
          // Roles and verification live on the avatar for every width
          // (KubusAvatarRoleBadge); the name carries no second mark.
          isVerified: false,
          showRoleBadges: false,
          isArtist: isArtist,
          isInstitution: isInstitution,
          roleLabel: isArtist || isInstitution ? null : roleLabel,
          identityStatus: identityStatus,
          density: density,
          nameStyle: nameStyle,
        );
        final plate = _IdentityPlate(accent: accent, child: identityContent);
        final identityPresentation = venueLayout
            ? identityContent
            : mobile
                ? Theme(
                    data: Theme.of(context).copyWith(
                      brightness: Brightness.dark,
                      colorScheme: Theme.of(context).colorScheme.copyWith(
                            brightness: Brightness.dark,
                            primary: KubusColorRoles.dark.active,
                            onPrimary: KubusColorRoles.dark.onActive,
                            surface: KubusColorRoles.dark.surface,
                            onSurface: KubusColorRoles.dark.foreground,
                          ),
                      extensions: [
                        ...Theme.of(context).extensions.values.where(
                              (extension) => extension is! KubusColorRoles,
                            ),
                        KubusColorRoles.dark,
                      ],
                    ),
                    child: plate,
                  )
                : plate;

        final cover = ProfileCoverMedia(
          cover: media,
          semanticLabel: coverSemanticLabel,
          embedded: true,
          unobstructed: venueLayout,
        );
        const coverKey = ValueKey<String>('profile-identity-hero-cover');

        final identity = avatarBesidePlate
            ? Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  ProfileAvatarMount(
                    castShadow: !venueLayout,
                    radius: avatarRadius,
                    isVerified: isVerified,
                    isArtist: isArtist,
                    isInstitution: isInstitution,
                    editLabel: onAvatarEdit == null ? null : avatarEditLabel,
                    onEdit: onAvatarEdit,
                    child: avatar,
                  ),
                  const SizedBox(width: KubusSpacing.md),
                  // Content stays as wide as its identity, not as wide as the
                  // entire row. The plate stays anchored to the cover/avatar.
                  Flexible(
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(
                        maxWidth: plateMaxWidth,
                      ),
                      child: identityPresentation,
                    ),
                  ),
                  if (actionsBeside) ...[
                    const SizedBox(width: KubusSpacing.lg),
                    SizedBox(
                      width: actionsColumnWidth,
                      // Actions align with the plate's top so Follow sits
                      // level with the name, not with the handle.
                      child: Padding(
                        padding: const EdgeInsets.only(top: KubusSpacing.sm),
                        child: actions,
                      ),
                    ),
                  ],
                ],
              )
            : Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  // Only exceptionally narrow containers stack the mark and
                  // identity. Ordinary phone widths use the shared row.
                  Align(
                    alignment: AlignmentDirectional.centerStart,
                    child: ProfileAvatarMount(
                      castShadow: !venueLayout,
                      radius: avatarRadius,
                      isVerified: isVerified,
                      isArtist: isArtist,
                      isInstitution: isInstitution,
                      editLabel: onAvatarEdit == null ? null : avatarEditLabel,
                      onEdit: onAvatarEdit,
                      child: avatar,
                    ),
                  ),
                  const SizedBox(height: KubusSpacing.sm),
                  identityPresentation,
                ],
              );
        final composition = actionsBeside || actions == null
            ? identity
            : Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                mainAxisSize: MainAxisSize.min,
                children: [
                  identity,
                  const SizedBox(height: KubusSpacing.md),
                  actions!,
                ],
              );

        if (venueLayout) {
          // Keep the 2:1 role artwork whole. Authored images use the shared
          // profile photo ratio and retain the phone's minimum photo height.
          final photoHeight = identityWidth / cover.imageAspectRatio;
          final frame = SizedBox(
            key: coverKey,
            height: media.hasImage
                ? (photoHeight < coverHeightWithImage
                    ? coverHeightWithImage
                    : photoHeight)
                : identityWidth / 2,
            child: Stack(
              fit: StackFit.expand,
              children: [cover, if (coverOverlay != null) coverOverlay!],
            ),
          );
          final venueIdentity = Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              composition,
              if (details != null) ...[
                const SizedBox(height: KubusSpacing.lg),
                details!,
              ],
            ],
          );
          if (splitVenue) {
            return Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(child: venueIdentity),
                SizedBox(width: gap),
                Expanded(child: frame),
              ],
            );
          }
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              frame,
              const SizedBox(height: KubusSpacing.md),
              venueIdentity,
            ],
          );
        }
        return Stack(
          clipBehavior: Clip.none,
          children: [
            // Positioned: painted behind, never the stack's sizing child, so a
            // growing plate cannot push the cover around.
            Positioned(
              top: 0,
              left: 0,
              right: 0,
              height: width < actionsBesideIdentityWidth
                  ? coverHeight
                  : coverHeight + plateOverlap,
              child: ClipRRect(
                key: coverKey,
                borderRadius: BorderRadius.circular(KubusRadius.lg),
                child: cover,
              ),
            ),
            Padding(
              padding: EdgeInsets.only(
                top: coverHeight - plateOverlap,
                left: KubusSpacing.md,
                right: KubusSpacing.md,
              ),
              child: composition,
            ),
          ],
        );
      },
    );
  }
}

/// The avatar's mount: no frame, no padding. A soft neutral shadow in the
/// avatar's own shape is the only separation from a photograph behind it.
/// The profile avatar's mount, shared by the public hero and the owner's own
/// profile headers: no frame, no padding. A soft neutral shadow in the
/// avatar's own shape is the only separation from a photograph behind it.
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
    final editLabel = this.editLabel?.trim();
    if (onEdit != null && editLabel != null && editLabel.isNotEmpty) {
      avatar = Tooltip(
        message: editLabel,
        child: Semantics(
          button: true,
          label: editLabel,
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
                      child: Icon(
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

class ProfileIdentityStat {
  const ProfileIdentityStat({
    required this.value,
    required this.label,
    this.onTap,
  });

  final String value;
  final String label;
  final VoidCallback? onTap;
}

/// A compact, text-first count row used by the frozen profile boards.
class ProfileIdentityStatsSummary extends StatelessWidget {
  const ProfileIdentityStatsSummary({
    super.key,
    required this.items,
  });

  final List<ProfileIdentityStat> items;

  Widget _buildStat(ProfileIdentityStat item, KubusColorRoles roles) {
    final label = Text.rich(
      TextSpan(
        children: [
          TextSpan(
            text: item.value,
            style: KubusTextStyles.detailCaption.copyWith(
              color: roles.foreground,
              fontWeight: FontWeight.w700,
            ),
          ),
          TextSpan(
            text: ' ${item.label}',
            style: KubusTextStyles.detailCaption.copyWith(
              color: roles.foregroundMuted,
            ),
          ),
        ],
      ),
    );
    if (item.onTap == null) return label;
    return Semantics(
      button: true,
      child: InkWell(onTap: item.onTap, child: label),
    );
  }

  @override
  Widget build(BuildContext context) {
    final roles = KubusColorRoles.of(context);
    return Wrap(
      spacing: KubusSpacing.xs,
      runSpacing: KubusSpacing.xs,
      children: [
        for (var index = 0; index < items.length; index++) ...[
          if (index > 0)
            Text('·',
                style: KubusTextStyles.detailCaption
                    .copyWith(color: roles.foregroundMuted)),
          _buildStat(items[index], roles),
        ],
      ],
    );
  }
}

/// Only framing differs between a venue hero and a standalone profile board.
/// A failed upload keeps its reserved frame, so the layout stays put.
class ProfileCoverMedia extends StatelessWidget {
  const ProfileCoverMedia({
    super.key,
    required this.cover,
    required this.semanticLabel,
    this.imageAspectRatio = 1.55,
    this.embedded = false,
    this.unobstructed = false,
  });

  final ProfileCover cover;
  final String? semanticLabel;
  final double imageAspectRatio;
  final bool embedded;

  /// A cover without overlaid identity needs no scrim and can show all media.
  final bool unobstructed;

  @override
  Widget build(BuildContext context) {
    if (!embedded && !cover.hasMedia) return const SizedBox.shrink();
    final fallback = embedded || cover.hasDrawing
        ? ProfileCoverField(cover: cover)
        : const SizedBox.shrink();
    final content = cover.hasImage
        ? KubusCachedImage(
            imageUrl: cover.imageUrl,
            fit: unobstructed ? BoxFit.contain : BoxFit.cover,
            filterQuality: embedded ? FilterQuality.medium : FilterQuality.low,
            semanticLabel: semanticLabel,
            excludeFromSemantics: semanticLabel == null,
            skipRecentlyFailed: true,
            placeholderBuilder: embedded
                ? (context) =>
                    ColoredBox(color: KubusColorRoles.of(context).surfaceRaised)
                : null,
            errorBuilder: (context, error, stackTrace) => fallback,
          )
        : fallback;
    if (embedded) {
      if (unobstructed || !cover.hasImage) return content;
      return Stack(
        fit: StackFit.expand,
        children: [
          content,
          // Light scrim settles the photograph beneath the avatar.
          IgnorePointer(
            child: DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [
                    Colors.black.withValues(alpha: 0.10),
                    Colors.transparent,
                    Colors.black.withValues(alpha: 0.26),
                  ],
                ),
              ),
            ),
          ),
        ],
      );
    }
    return AspectRatio(
      aspectRatio: cover.hasImage ? imageAspectRatio : 2,
      child: ClipRect(child: content),
    );
  }
}

/// Contextual glass over the cover: tinted with the surface colour so the name
/// and handle keep ordinary foreground contrast, closed by a hairline whose
/// leading edge catches the role accent. One layer of glass, no nesting, no
/// glow.
class _IdentityPlate extends StatelessWidget {
  const _IdentityPlate({required this.accent, required this.child});

  final Color accent;

  final Widget child;

  @override
  Widget build(BuildContext context) {
    final roles = KubusColorRoles.of(context);
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final radius = BorderRadius.circular(KubusRadius.md);

    return DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: radius,
        border: Border.all(
          color: accent.withValues(alpha: isDark ? 0.34 : 0.26),
          width: KubusSizes.hairline,
        ),
      ),
      child: ClipRRect(
        borderRadius: radius,
        child: LiquidGlassPanel(
          borderRadius: radius,
          showBorder: false,
          backgroundColor: roles.surface.withValues(
            alpha: isDark ? 0.84 : 0.88,
          ),
          padding: const EdgeInsets.all(KubusSpacing.md),
          child: child,
        ),
      ),
    );
  }
}

class _IdentityContent extends StatelessWidget {
  const _IdentityContent({
    required this.accent,
    required this.displayName,
    required this.handle,
    required this.isVerified,
    required this.showRoleBadges,
    required this.isArtist,
    required this.isInstitution,
    required this.roleLabel,
    required this.identityStatus,
    required this.density,
    required this.nameStyle,
    this.boardLayout = false,
    this.boardRoleGap = KubusSpacing.xs,
    this.showHandle = true,
  });

  final Color accent;
  final String displayName;
  final String? handle;
  final bool isVerified;
  final bool showRoleBadges;
  final bool isArtist;
  final bool isInstitution;
  final String? roleLabel;
  final Widget? identityStatus;
  final ProfileIdentityDensity density;
  final TextStyle? nameStyle;
  final bool boardLayout;
  final double boardRoleGap;
  final bool showHandle;

  @override
  Widget build(BuildContext context) {
    final roles = KubusColorRoles.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        if ((roleLabel ?? '').trim().isNotEmpty && !boardLayout) ...[
          Row(
            children: [
              Container(
                width: KubusSpacing.md,
                height: KubusSizes.hairline + 1,
                color: accent,
              ),
              const SizedBox(width: KubusSpacing.xs),
              Flexible(
                child: Text(
                  roleLabel!.toUpperCase(),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: KubusTextStyles.structuralLabel.copyWith(
                    color: roles.foregroundMuted,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: KubusSpacing.sm),
        ],
        ProfileIdentityBlock(
          displayName: displayName,
          handle: handle,
          showHandle: showHandle,
          isVerified: isVerified,
          showRoleBadges: showRoleBadges,
          isArtist: isArtist,
          isInstitution: isInstitution,
          density: density,
          nameStyle: nameStyle,
          // A profile's own name is never cut short.
          maxNameLines: boardLayout ? 6 : 2,
          nameColor: roles.foreground,
          handleColor: roles.foregroundMuted,
        ),
        if ((roleLabel ?? '').trim().isNotEmpty && boardLayout) ...[
          SizedBox(height: boardRoleGap),
          Text(
            roleLabel!,
            style: KubusTextStyles.detailCaption.copyWith(
              color: roles.foregroundMuted,
            ),
          ),
        ],
        if (identityStatus != null) ...[
          const SizedBox(height: KubusSpacing.sm),
          identityStatus!,
        ],
      ],
    );
  }
}
