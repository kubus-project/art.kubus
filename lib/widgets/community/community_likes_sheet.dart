import 'package:flutter/material.dart';

import '../../community/community_interactions.dart';
import '../../l10n/app_localizations.dart';
import '../../models/profile_identity_data.dart';
import '../../providers/community_session.dart';
import '../../utils/design_tokens.dart';
import '../../utils/profile_identity_navigation.dart';
import '../../utils/profile_handle.dart';
import '../identity/kubus_identity_avatar.dart';
import '../common/kubus_glass_icon_button.dart';
import '../common/kubus_screen_header.dart';
import '../empty_state_card.dart';
import '../glass_components.dart';
import '../inline_loading.dart';
import '../../widgets/common/kubus_account_watch.dart';

Future<void> showCommunityLikesSheet({
  required BuildContext context,
  required String title,
  required Future<List<CommunityLikeUser>> Function() loader,
  required String Function(DateTime likedAt) formatTimeAgo,
  required String errorMessage,
  required String unnamedUserLabel,
  bool showDetailedError = false,
  bool isScrollControlled = false,
  ValueChanged<ProfileIdentityData>? onOpenProfileIdentity,
  bool allowFabricatedFallback = false,
}) {
  final theme = Theme.of(context);
  final l10n = AppLocalizations.of(context)!;
  // Start only once the sheet can subscribe to an immediate failure.
  late final future = loader();

  return showAccountModalBottomSheet<void>(
    context: context,
    backgroundColor: Colors.transparent,
    isScrollControlled: isScrollControlled,
    builder: (sheetContext) {
      final mediaQuery = MediaQuery.of(sheetContext);
      final heightFactor = isScrollControlled ? 0.6 : 9.0 / 16.0;
      final sheetHeight = mediaQuery.size.height * heightFactor;
      final contentHeight = (sheetHeight - mediaQuery.padding.bottom)
          .clamp(0.0, sheetHeight)
          .toDouble();
      return SizedBox(
        height: sheetHeight,
        child: BackdropGlassSheet(
          showHandle: false,
          showBorder: false,
          padding: EdgeInsets.zero,
          backgroundColor: theme.colorScheme.surface,
          child: SizedBox(
            height: contentHeight,
            child: Column(
              children: [
                const SizedBox(height: KubusSpacing.sm),
                ExcludeSemantics(
                  child: Container(
                    height: KubusSpacing.xs,
                    width: KubusSpacing.xl,
                    decoration: BoxDecoration(
                      color:
                          theme.colorScheme.onSurface.withValues(alpha: 0.18),
                      borderRadius: BorderRadius.circular(KubusRadius.xl),
                    ),
                  ),
                ),
                const SizedBox(height: KubusSpacing.md),
                KubusSheetHeader(
                  title: title,
                  trailing: KubusGlassIconButton(
                    icon: Icons.close,
                    tooltip:
                        MaterialLocalizations.of(context).closeButtonTooltip,
                    onPressed: () => Navigator.of(sheetContext).pop(),
                  ),
                ),
                Expanded(
                  child: FutureBuilder<List<CommunityLikeUser>>(
                    future: future,
                    builder: (context, snapshot) {
                      if (snapshot.connectionState != ConnectionState.done) {
                        return const Center(
                          child: SizedBox(
                            width: KubusSpacing.xl,
                            height: KubusSpacing.xl,
                            child: InlineLoading(
                              expand: true,
                              shape: BoxShape.circle,
                              tileSize: 4.0,
                            ),
                          ),
                        );
                      }

                      if (snapshot.hasError) {
                        if (snapshot.error is CommunitySessionChanged) {
                          return const CloseSheetOnSessionChange();
                        }
                        if (!showDetailedError) {
                          return Center(
                            child: Padding(
                              padding: const EdgeInsets.all(KubusSpacing.lg),
                              child: Text(
                                errorMessage,
                                style: KubusTypography.textTheme.bodyMedium
                                    ?.copyWith(
                                  color: theme.colorScheme.onSurface,
                                ),
                              ),
                            ),
                          );
                        }

                        return Center(
                          child: Padding(
                            padding: const EdgeInsets.all(KubusSpacing.lg),
                            child: Column(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                Icon(
                                  Icons.error_outline,
                                  color: theme.colorScheme.error,
                                  size: 36,
                                ),
                                const SizedBox(height: KubusSpacing.sm),
                                Text(
                                  errorMessage,
                                  style: KubusTypography.textTheme.bodyMedium
                                      ?.copyWith(
                                    color: theme.colorScheme.onSurface,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        );
                      }

                      final likes = snapshot.data ?? <CommunityLikeUser>[];
                      if (likes.isEmpty) {
                        return Center(
                          child: EmptyStateCard(
                            icon: Icons.favorite_border,
                            title: l10n.postDetailNoLikesTitle,
                            description: l10n.postDetailNoLikesDescription,
                          ),
                        );
                      }

                      return ListView.separated(
                        padding: const EdgeInsets.symmetric(
                          horizontal: KubusSpacing.lg,
                          vertical: KubusSpacing.sm,
                        ),
                        itemCount: likes.length,
                        separatorBuilder: (_, __) => Divider(
                          color:
                              theme.colorScheme.outline.withValues(alpha: 0.3),
                        ),
                        itemBuilder: (context, index) {
                          final user = likes[index];
                          final identity = user.profileIdentityData;
                          final subtitleParts = <String>[];
                          final handle = ProfileHandle.normalize(user.username);
                          if (handle != null) subtitleParts.add(handle);
                          if (user.likedAt != null) {
                            subtitleParts.add(formatTimeAgo(user.likedAt!));
                          }
                          return ListTile(
                            onTap: () {
                              if (onOpenProfileIdentity != null) {
                                onOpenProfileIdentity(identity);
                              } else {
                                openProfileIdentity(context, identity);
                              }
                            },
                            contentPadding: EdgeInsets.zero,
                            leading: KubusIdentityAvatar(
                              wallet: identity.walletSeed,
                              avatarUrl: identity.avatarUrl,
                              isArtist: identity.isArtist,
                              isInstitution: identity.isInstitution,
                              isVerified: identity.isVerified,
                              radius: 20,
                              enableProfileNavigation: false,
                              fetchMissingAvatar: false,
                              allowFabricatedFallback: allowFabricatedFallback,
                            ),
                            title: Text(
                              identity.label.isNotEmpty
                                  ? identity.label
                                  : unnamedUserLabel,
                              style: KubusTypography.textTheme.bodyMedium
                                  ?.copyWith(fontWeight: FontWeight.w600),
                            ),
                            subtitle: subtitleParts.isNotEmpty
                                ? Text(
                                    subtitleParts.join(' • '),
                                    style:
                                        KubusTextStyles.navMetaLabel.copyWith(
                                      color: theme.colorScheme.onSurface
                                          .withValues(alpha: 0.6),
                                    ),
                                  )
                                : null,
                          );
                        },
                      );
                    },
                  ),
                ),
              ],
            ),
          ),
        ),
      );
    },
  );
}

/// Closes the sheet it sits in when its load was cancelled by a sign-out or
/// an account switch: the list belonged to the previous session, so there is
/// nothing true left to show, and a blank sheet would look broken.
class CloseSheetOnSessionChange extends StatefulWidget {
  const CloseSheetOnSessionChange({super.key});

  @override
  State<CloseSheetOnSessionChange> createState() =>
      _CloseSheetOnSessionChangeState();
}

class _CloseSheetOnSessionChangeState extends State<CloseSheetOnSessionChange> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final route = ModalRoute.of(context);
      if (route == null || !route.isCurrent) return;
      Navigator.of(context).pop();
    });
  }

  @override
  Widget build(BuildContext context) => const SizedBox.shrink();
}
