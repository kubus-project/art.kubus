import 'package:flutter/material.dart';

import '../models/profile_identity_data.dart';
import '../utils/design_tokens.dart';
import '../utils/profile_package_prefetcher.dart';
import '../utils/user_profile_navigation.dart';
import 'avatar_widget.dart';
import 'common/kubus_family_brand.dart';
import 'common/kubus_flat_tap.dart';
import 'identity/kubus_identity_avatar.dart';

export '../models/profile_identity_data.dart';

enum ProfileIdentityLayout {
  row,
  stacked,
}

class ProfileIdentitySummary extends StatelessWidget {
  const ProfileIdentitySummary({
    super.key,
    required this.identity,
    this.layout = ProfileIdentityLayout.row,
    this.avatarRadius = 20,
    this.allowFabricatedFallback = true,
    this.fetchMissingAvatar = true,
    this.enableProfileNavigation = false,
    this.onTap,
    this.titleStyle,
    this.subtitleStyle,
    this.titleSuffix,
    this.titleSuffixControl,
    this.wrapTitle = false,
    this.trailing,
    this.textAlign,
    this.cornerRadiusFactor = AvatarWidget.defaultCornerRadiusFactor,
    this.minTapHeight = 0,
  });

  final ProfileIdentityData identity;
  final ProfileIdentityLayout layout;
  final double avatarRadius;
  final bool allowFabricatedFallback;
  final bool fetchMissingAvatar;
  final bool enableProfileNavigation;
  final VoidCallback? onTap;
  final TextStyle? titleStyle;
  final TextStyle? subtitleStyle;
  final Widget? titleSuffix;

  /// A separately reachable control that follows [titleSuffix] on the name row.
  final Widget? titleSuffixControl;

  /// Lets a long name take two lines, with [titleSuffix] under it where the
  /// two do not fit side by side.
  final bool wrapTitle;
  final Widget? trailing;
  final TextAlign? textAlign;

  /// The avatar's corner, as a share of its edge. The family's flat surfaces
  /// pass 0: avatars are squares there.
  final double cornerRadiusFactor;

  /// The least height of the tappable row. The flat surfaces pass 48, since a
  /// small avatar beside a name without a handle is a 28 px target. With it
  /// the row is one flat button ([KubusFlatTap]): its name, tap and keyboard
  /// focus are one node.
  final double minTapHeight;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final effectiveTitleStyle = titleStyle ??
        theme.textTheme.titleMedium?.copyWith(
          color: scheme.onSurface,
          fontWeight: FontWeight.w700,
        );
    final effectiveSubtitleStyle = subtitleStyle ??
        theme.textTheme.bodySmall?.copyWith(
          color: scheme.onSurface.withValues(alpha: 0.62),
        );
    final effectiveTextAlign = textAlign ??
        (layout == ProfileIdentityLayout.stacked
            ? TextAlign.center
            : TextAlign.start);
    void prefetchHighIntent() {
      if (!identity.canOpenProfile) return;
      ProfilePackagePrefetcher.prefetchHighIntent(
        identity.userId!,
        username: identity.username,
      );
    }

    final usesBuiltInNavigation =
        onTap == null && enableProfileNavigation && identity.canOpenProfile;
    final resolvedOnTap = onTap ??
        (usesBuiltInNavigation
            ? () {
                prefetchHighIntent();
                UserProfileNavigation.open(
                  context,
                  userId: identity.userId!,
                  username: identity.username,
                );
              }
            : null);
    if (enableProfileNavigation && identity.canOpenProfile) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        ProfilePackagePrefetcher.prefetchVisible(
          identity.userId!,
          username: identity.username,
        );
      });
    }

    final flatTap = minTapHeight > 0 &&
        trailing == null &&
        titleSuffixControl == null &&
        resolvedOnTap != null;
    final controlTap = minTapHeight > 0 &&
        trailing == null &&
        titleSuffixControl != null &&
        resolvedOnTap != null;

    final child = switch (layout) {
      ProfileIdentityLayout.row => Row(
          children: [
            // Avatar badge, name and handle are announced as one identity
            // (name, handle, roles, verification); the trailing control keeps
            // its own semantics.
            Expanded(
              child: MergeSemantics(
                child: Row(
                  children: [
                    KubusIdentityAvatar.fromIdentity(
                      identity,
                      radius: avatarRadius,
                      allowFabricatedFallback: allowFabricatedFallback,
                      fetchMissingAvatar: fetchMissingAvatar,
                      enableProfileNavigation: enableProfileNavigation,
                      cornerRadiusFactor: cornerRadiusFactor,
                      speakInitials: !flatTap,
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: _IdentityTextBlock(
                        label: identity.label,
                        handle: identity.handle,
                        titleStyle: effectiveTitleStyle,
                        subtitleStyle: effectiveSubtitleStyle,
                        textAlign: effectiveTextAlign,
                        titleSuffix: titleSuffix,
                        wrapTitle: wrapTitle,
                      ),
                    ),
                  ],
                ),
              ),
            ),
            if (trailing != null) ...[
              const SizedBox(width: 12),
              trailing!,
            ],
            if (titleSuffixControl != null) titleSuffixControl!,
          ],
        ),
      ProfileIdentityLayout.stacked => Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            MergeSemantics(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  KubusIdentityAvatar.fromIdentity(
                    identity,
                    radius: avatarRadius,
                    allowFabricatedFallback: allowFabricatedFallback,
                    fetchMissingAvatar: fetchMissingAvatar,
                    enableProfileNavigation: enableProfileNavigation,
                    cornerRadiusFactor: cornerRadiusFactor,
                    speakInitials: !flatTap,
                  ),
                  const SizedBox(height: 10),
                  _IdentityTextBlock(
                    label: identity.label,
                    handle: identity.handle,
                    titleStyle: effectiveTitleStyle,
                    subtitleStyle: effectiveSubtitleStyle,
                    textAlign: effectiveTextAlign,
                    titleSuffix: titleSuffix,
                    centerTitleRow: true,
                  ),
                  if (titleSuffixControl != null) titleSuffixControl!,
                ],
              ),
            ),
            if (trailing != null) ...[
              const SizedBox(height: 10),
              trailing!,
            ],
          ],
        ),
    };

    if (resolvedOnTap == null) {
      return child;
    }

    void open() {
      if (usesBuiltInNavigation) {
        prefetchHighIntent();
      }
      resolvedOnTap();
    }

    final body = minTapHeight > 0
        ? ConstrainedBox(
            constraints: BoxConstraints(minHeight: minTapHeight),
            child: child,
          )
        : child;
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: usesBuiltInNavigation ? (_) => prefetchHighIntent() : null,
      child: flatTap
          ? KubusFlatTap(onTap: open, child: body)
          : controlTap
              ? KubusFlatTap.around(onTap: open, child: body)
              : GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: open,
                  child: body,
                ),
    );
  }
}

class _IdentityTextBlock extends StatelessWidget {
  const _IdentityTextBlock({
    required this.label,
    required this.handle,
    required this.titleStyle,
    required this.subtitleStyle,
    required this.textAlign,
    this.titleSuffix,
    this.wrapTitle = false,
    this.centerTitleRow = false,
  });

  final String label;
  final String? handle;
  final TextStyle? titleStyle;
  final TextStyle? subtitleStyle;
  final TextAlign textAlign;
  final Widget? titleSuffix;
  final bool wrapTitle;
  final bool centerTitleRow;

  @override
  Widget build(BuildContext context) {
    final title = KubusFamilyBrandText(
      label,
      maxLines: wrapTitle ? 2 : 1,
      overflow: TextOverflow.ellipsis,
      textAlign: textAlign,
      style: titleStyle,
    );

    final titleRow = titleSuffix == null
        ? title
        : wrapTitle
            ? Wrap(
                spacing: KubusSpacing.sm,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [title, titleSuffix!],
              )
            : Row(
                mainAxisSize:
                    centerTitleRow ? MainAxisSize.min : MainAxisSize.max,
                mainAxisAlignment: centerTitleRow
                    ? MainAxisAlignment.center
                    : MainAxisAlignment.start,
                children: [
                  Flexible(child: title),
                  const SizedBox(width: KubusSpacing.sm),
                  titleSuffix!,
                ],
              );

    return Column(
      crossAxisAlignment:
          centerTitleRow ? CrossAxisAlignment.center : CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        titleRow,
        if ((handle ?? '').trim().isNotEmpty) ...[
          const SizedBox(height: 2),
          Text(
            handle!.trim(),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            textAlign: textAlign,
            style: subtitleStyle,
          ),
        ],
      ],
    );
  }
}
