import 'package:flutter/foundation.dart' show listEquals;
import 'package:flutter/material.dart';

import '../../l10n/app_localizations.dart';
import '../../models/profile_identity_data.dart';
import '../../models/user.dart';
import '../../services/user_service.dart';
import '../../utils/design_tokens.dart';
import '../../utils/kubus_color_roles.dart';
import '../../utils/wallet_utils.dart';
import '../avatar_widget.dart';
import '../common/kubus_stock_icon.dart';

/// The one drawing of an account's artist / institution / verified marks.
///
/// Every surface that shows an avatar and has authoritative role information
/// anchors the marks to the avatar's lower-right corner through this widget, so
/// a role looks the same on a profile hero, a Community post, a quoted post and
/// a people list, on phones and on desktop. Nothing is drawn for an account
/// whose roles are unknown: callers pass only what their data states, and the
/// marks are never inferred from a name, a handle or a wallet.
///
/// Placement hierarchy on one avatar (corners never share a mark):
///  * top-right: presence dot, drawn by [AvatarWidget];
///  * bottom-right: this role badge (a verified check sits on its upper-right
///    edge, so verification is always readable beside any role);
///  * bottom-left: the avatar edit control, drawn by `ProfileAvatarMount`.
///
/// The badge is click-through: it never takes the avatar's tap target.
class KubusAvatarRoleBadge extends StatelessWidget {
  const KubusAvatarRoleBadge({
    super.key,
    required this.avatarRadius,
    this.isArtist = false,
    this.isInstitution = false,
    this.isVerified = false,
  });

  /// The avatar's radius. The badge scales with it, within readable bounds.
  final double avatarRadius;
  final bool isArtist;
  final bool isInstitution;
  final bool isVerified;

  bool get hasRole => isArtist || isInstitution;
  bool get isVisible => hasRole || isVerified;

  /// Badge height for an avatar of [avatarRadius]: 40% of the avatar, never
  /// below a legible 14 px or above the profile hero's 20 px.
  static double heightFor(double avatarRadius) =>
      (avatarRadius * 2 * 0.4).clamp(14.0, 20.0).toDouble();

  /// The spoken label: every role and the verification, joined.
  static String semanticLabel(
    AppLocalizations l10n, {
    required bool isArtist,
    required bool isInstitution,
    required bool isVerified,
  }) =>
      [
        if (isArtist) l10n.badgeArtistLabel,
        if (isInstitution) l10n.badgeInstitutionLabel,
        if (isVerified) l10n.peopleVerifiedLabel,
      ].where((label) => label.isNotEmpty).join(', ');

  @override
  Widget build(BuildContext context) {
    if (!isVisible) return const SizedBox.shrink();
    final roles = KubusColorRoles.of(context);
    // A standalone card can have a Material locale without the app delegate.
    // Keep its role announcement in the host language where supported.
    final l10n = AppLocalizations.of(context) ??
        lookupAppLocalizations(
          Localizations.localeOf(context).languageCode == 'sl'
              ? const Locale('sl')
              : const Locale('en'),
        );
    final dual = isArtist && isInstitution;
    final height = heightFor(avatarRadius);
    final width = dual ? height * 1.4 : height;
    final glyph = dual ? height * 0.6 : height * 0.7;
    final roleColor = isInstitution
        ? roles.institutionBadgeAccent
        : isArtist
            ? roles.artistBadgeAccent
            : roles.success;
    final foreground = roleColor.computeLuminance() > 0.179
        ? KubusColorRoles.light.foreground
        : KubusColorRoles.dark.foreground;
    final check = (height * 0.5).clamp(8.0, 10.0).toDouble();

    return IgnorePointer(
      child: Semantics(
        label: semanticLabel(
          l10n,
          isArtist: isArtist,
          isInstitution: isInstitution,
          isVerified: isVerified,
        ),
        child: ExcludeSemantics(
          child: DecoratedBox(
            key: const ValueKey<String>('profile-avatar-role-badge'),
            decoration: BoxDecoration(
              color: roleColor,
              borderRadius: BorderRadius.circular(
                AvatarWidget.shapeRadiusFor(radius: height / 2),
              ),
            ),
            child: SizedBox(
              width: width,
              height: height,
              child: Stack(
                clipBehavior: Clip.none,
                children: [
                  Center(
                    child: dual
                        ? Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              KubusStockIcon(
                                Icons.brush_rounded,
                                color: foreground,
                                size: glyph,
                              ),
                              KubusStockIcon(
                                Icons.account_balance_rounded,
                                color: foreground,
                                size: glyph,
                              ),
                            ],
                          )
                        : KubusStockIcon(
                            isInstitution
                                ? Icons.account_balance_rounded
                                : isArtist
                                    ? Icons.brush_rounded
                                    : Icons.verified_rounded,
                            color: foreground,
                            size: glyph,
                          ),
                  ),
                  if (isVerified && hasRole)
                    Positioned(
                      top: -check * 0.4,
                      right: -check * 0.4,
                      child: DecoratedBox(
                        key: const ValueKey<String>('profile-avatar-verified'),
                        decoration: BoxDecoration(
                          color: roles.success,
                          shape: BoxShape.circle,
                          border: Border.all(
                            color: foreground,
                            width: KubusSizes.hairline,
                          ),
                        ),
                        child: KubusStockIcon(
                          Icons.check_rounded,
                          size: check,
                          color: roles.onActive,
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// An [AvatarWidget] with the canonical role badge on its lower-right corner.
///
/// Use this wherever an account's avatar appears. Roles come from, in order of
/// authority, what the caller states ([isArtist] / [isInstitution] /
/// [isVerified], usually from the source payload) and what the shared profile
/// cache ([UserService.getCachedUser]) already holds for the account. The
/// cache is read, never fetched: no profile request is made on behalf of the
/// badge. With no stated role and no verification it renders exactly like a
/// plain [AvatarWidget].
class KubusIdentityAvatar extends StatefulWidget {
  const KubusIdentityAvatar({
    super.key,
    required this.wallet,
    this.subjectId,
    this.walletAliases = const <String>[],
    this.avatarUrl,
    this.displayName,
    this.radius = 18,
    this.isArtist = false,
    this.isInstitution = false,
    this.isVerified = false,
    this.roleStatements,
    this.resolveCachedRoles = true,
    this.enableProfileNavigation = true,
    this.allowFabricatedFallback = false,
    this.fetchMissingAvatar = true,
    this.showStatusIndicator = true,
    this.isOnline,
    this.isLoading = false,
    this.heroTag,
    this.borderWidth = 0,
    this.borderColor,
    this.cornerRadiusFactor = AvatarWidget.defaultCornerRadiusFactor,
    this.speakInitials = true,
    this.showRoleBadge = true,
  });

  /// Off where the picture is a drawing in a list and a sticker only hides it.
  final bool showRoleBadge;

  /// A venue owns its portrait even when its row links to a manager profile.
  /// Keep the venue ID out of the account cache, avatar fetches and presence.
  factory KubusIdentityAvatar.forInstitution(
    ProfileIdentityData identity, {
    required String institutionId,
    required double radius,
    double cornerRadiusFactor = AvatarWidget.defaultCornerRadiusFactor,
    bool showRoleBadge = true,
  }) =>
      KubusIdentityAvatar(
        showRoleBadge: showRoleBadge,
        subjectId: institutionId,
        wallet: '',
        displayName: identity.label,
        avatarUrl: identity.avatarUrl,
        isArtist: identity.isArtist,
        isInstitution: true,
        isVerified: identity.isVerified,
        radius: radius,
        cornerRadiusFactor: cornerRadiusFactor,
        fetchMissingAvatar: false,
        resolveCachedRoles: false,
        enableProfileNavigation: false,
        showStatusIndicator: false,
      );

  /// The avatar of an account described by [identity]: identifiers, label,
  /// profile-fetch policy and stated roles are derived the one canonical way.
  factory KubusIdentityAvatar.fromIdentity(
    ProfileIdentityData identity, {
    Key? key,
    String? wallet,
    String? subjectId,
    double radius = 20,
    bool allowFabricatedFallback = true,
    bool fetchMissingAvatar = true,
    bool enableProfileNavigation = false,
    bool resolveCachedRoles = true,
    bool showStatusIndicator = true,
    bool? isOnline,
    String? heroTag,
    double cornerRadiusFactor = AvatarWidget.defaultCornerRadiusFactor,
    bool speakInitials = true,
  }) {
    final avatarWallet = wallet ??
        identity.navigationIdentifier ??
        identity.username ??
        identity.walletSeed;
    return KubusIdentityAvatar(
      key: key,
      wallet: avatarWallet,
      subjectId: subjectId,
      walletAliases: <String>[
        if (identity.walletSeed.trim().isNotEmpty &&
            identity.walletSeed.trim() != avatarWallet &&
            identity.walletSeed.trim() !=
                (identity.navigationIdentifier ?? identity.username) &&
            WalletUtils.looksLikeWallet(identity.walletSeed.trim()))
          identity.walletSeed.trim(),
      ],
      avatarUrl: identity.avatarUrl,
      displayName: identity.avatarInitialsSource,
      radius: radius,
      isArtist: identity.isArtist,
      isInstitution: identity.isInstitution,
      isVerified: identity.isVerified,
      roleStatements: identity.statedRoles,
      resolveCachedRoles: resolveCachedRoles,
      allowFabricatedFallback: allowFabricatedFallback,
      // A display-only avatar seed is not a profile identifier.
      fetchMissingAvatar: fetchMissingAvatar && identity.canOpenProfile,
      enableProfileNavigation:
          enableProfileNavigation && identity.canOpenProfile,
      showStatusIndicator: showStatusIndicator,
      isOnline: isOnline,
      heroTag: heroTag,
      cornerRadiusFactor: cornerRadiusFactor,
      speakInitials: speakInitials,
    );
  }

  final String wallet;
  final String? subjectId;

  /// Other stable identifiers for this same profile, used for cache-update
  /// events when one API surface addresses the profile by account ID and
  /// another emits updates by linked wallet.
  final List<String> walletAliases;
  final String? avatarUrl;
  final String? displayName;
  final double radius;
  final bool isArtist;
  final bool isInstitution;
  final bool isVerified;
  final ProfileIdentityRoles? roleStatements;

  /// Add the roles the shared profile cache holds for [wallet]. Turn off only
  /// where the caller has a fuller statement of its own (an owner's profile).
  final bool resolveCachedRoles;
  final bool enableProfileNavigation;
  final bool allowFabricatedFallback;
  final bool fetchMissingAvatar;
  final bool showStatusIndicator;
  final bool? isOnline;
  final bool isLoading;
  final String? heroTag;
  final double borderWidth;
  final Color? borderColor;
  final double cornerRadiusFactor;

  /// See [AvatarWidget.speakInitials]. The role badge keeps its own label.
  final bool speakInitials;

  @override
  State<KubusIdentityAvatar> createState() => _KubusIdentityAvatarState();
}

class _KubusIdentityAvatarState extends State<KubusIdentityAvatar> {
  /// Roles of the profile the avatar's own lookup resolved. The lookup may
  /// cache its user under a canonical wallet rather than [widget.wallet] (a
  /// profile UUID, for one), so the returned user is the authority here.
  ProfileIdentityRoles? _resolvedRoles;

  /// Identifiers compare trimmed; EVM hex addresses also compare
  /// case-insensitively, so a case-only difference is the same identity.
  static String _identityKey(String value) {
    final trimmed = value.trim();
    return RegExp(r'^0x', caseSensitive: false).hasMatch(trimmed)
        ? trimmed.toLowerCase()
        : trimmed;
  }

  static bool _sameIdentity(KubusIdentityAvatar a, KubusIdentityAvatar b) =>
      _identityKey(a.wallet) == _identityKey(b.wallet) &&
      listEquals(
        a.walletAliases.map(_identityKey).toList(),
        b.walletAliases.map(_identityKey).toList(),
      );

  @override
  void didUpdateWidget(covariant KubusIdentityAvatar oldWidget) {
    super.didUpdateWidget(oldWidget);
    // Only a different account invalidates the lookup's roles. The next build
    // reads the new identity's cached roles synchronously, so its first frame
    // already carries them, before any lookup completes.
    if (!_sameIdentity(oldWidget, widget)) {
      _resolvedRoles = null;
    }
  }

  void _onProfileResolved(User? user) {
    // A failed or synthetic lookup states nothing: keep the roles already
    // known. [User.roleStatements] carries only what the record states.
    if (!mounted || user == null) return;
    final statements = user.roleStatements;
    if (statements == _resolvedRoles) return;
    setState(() {
      _resolvedRoles = statements;
    });
  }

  /// Roles the shared profile cache states for [KubusIdentityAvatar.wallet] or
  /// an alias. Read-only; keeps the cached user's stated/unstated fields.
  ProfileIdentityRoles _cachedRoles() {
    if (!widget.resolveCachedRoles) return ProfileIdentityRoles.none;
    final user = <String>{
      widget.wallet.trim(),
      ...widget.walletAliases.map((alias) => alias.trim()),
    }.where((identifier) => identifier.isNotEmpty).map((identifier) {
      return UserService.getCachedUser(identifier) ??
          UserService.getCachedUser(WalletUtils.normalize(identifier));
    }).firstWhere((cached) => cached != null, orElse: () => null);
    if (user == null) return ProfileIdentityRoles.none;
    return user.roleStatements;
  }

  ProfileIdentityRoles _identityRoles() {
    final stated = widget.roleStatements ??
        ProfileIdentityRoles(
          isArtist: widget.isArtist,
          isInstitution: widget.isInstitution,
          isVerified: widget.isVerified,
        );
    if (!widget.resolveCachedRoles) return stated;
    // Cached roles fill what the caller leaves unstated; the stated roles
    // then win where stated, true or false. A completed profile lookup is a
    // newer statement and merges over both, field by field.
    final base = _cachedRoles().merge(stated);
    final resolved = _resolvedRoles;
    return resolved == null ? base : base.merge(resolved);
  }

  @override
  Widget build(BuildContext context) {
    final roles = _identityRoles();
    final avatar = AvatarWidget(
      wallet: widget.wallet,
      subjectId: widget.subjectId,
      isInstitution: roles.isInstitution,
      walletAliases: widget.walletAliases,
      avatarUrl: widget.avatarUrl,
      displayName: widget.displayName,
      radius: widget.radius,
      enableProfileNavigation: widget.enableProfileNavigation,
      allowFabricatedFallback: widget.allowFabricatedFallback,
      fetchMissingAvatar: widget.fetchMissingAvatar,
      showStatusIndicator: widget.showStatusIndicator,
      isOnline: widget.isOnline,
      isLoading: widget.isLoading,
      heroTag: widget.heroTag,
      borderWidth: widget.borderWidth,
      borderColor: widget.borderColor,
      cornerRadiusFactor: widget.cornerRadiusFactor,
      speakInitials: widget.speakInitials,
      // The avatar's own lookup resolves the profile; take its roles.
      onProfileResolved: widget.resolveCachedRoles ? _onProfileResolved : null,
    );
    final badge = KubusAvatarRoleBadge(
      avatarRadius: widget.radius,
      isArtist: roles.isArtist,
      isInstitution: roles.isInstitution,
      isVerified: roles.isVerified,
    );
    if (!widget.showRoleBadge || !badge.isVisible) return avatar;
    return Stack(
      clipBehavior: Clip.none,
      children: [
        avatar,
        Positioned(right: 0, bottom: 0, child: badge),
      ],
    );
  }
}
