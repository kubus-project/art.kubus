import 'dart:async';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../l10n/app_localizations.dart';
import '../../models/achievement_preview_data_state.dart';
import '../../models/achievement_progress.dart' as legacy;
import '../../models/achievements.dart' as backend;
import '../../providers/profile_provider.dart';
import '../../providers/task_provider.dart';
import '../../screens/web3/achievements/achievements_page.dart';
import '../../utils/kubus_family_tokens.dart';
import '../../widgets/achievement/badge_board.dart';
import '../../widgets/achievement/badge_cell.dart';
import '../../widgets/common/kubus_family_brand.dart';
import '../../widgets/home/home_parts.dart' show HomeLink;
import '../../widgets/inline_loading.dart';
import 'profile_section_heading.dart';

enum ProfileAchievementsPreviewMode {
  ownProfile,
  publicProfile,
}

class ProfileAchievementsPreviewSection extends StatelessWidget {
  const ProfileAchievementsPreviewSection({
    super.key,
    required this.mode,
    this.compact = false,
    this.limit = 6,
    this.onViewAll,
    this.publicProgress,
    this.publicDefinitions,
    this.onRetry,
    this.dataState = AchievementPreviewDataState.ready,
    this.showWhenEmpty = true,
    this.padding,
  });

  final ProfileAchievementsPreviewMode mode;
  final bool compact;
  final int limit;
  final VoidCallback? onViewAll;
  final List<legacy.AchievementProgress>? publicProgress;
  final List<backend.AchievementDefinition>? publicDefinitions;
  final VoidCallback? onRetry;
  final AchievementPreviewDataState dataState;
  final bool showWhenEmpty;
  final EdgeInsetsGeometry? padding;

  @override
  Widget build(BuildContext context) {
    switch (mode) {
      case ProfileAchievementsPreviewMode.ownProfile:
        return Consumer2<TaskProvider, ProfileProvider>(
          builder: (context, taskProvider, profileProvider, _) {
            if (!profileProvider.preferences.showAchievements) {
              return const SizedBox.shrink();
            }
            if (!taskProvider.hasBackendAchievementDefinitions) {
              if (taskProvider.achievementHydrationStatus ==
                      AchievementHydrationStatus.loading ||
                  taskProvider.achievementHydrationStatus ==
                      AchievementHydrationStatus.idle) {
                return _buildSection(
                  context,
                  null,
                  state: AchievementPreviewDataState.loading,
                );
              }
              if (taskProvider.achievementHydrationStatus ==
                  AchievementHydrationStatus.failed) {
                return _buildSection(
                  context,
                  null,
                  state: AchievementPreviewDataState.unavailable,
                  onRetry: () => unawaited(
                    taskProvider.refreshAchievementsForCurrentUser(),
                  ),
                );
              }
            }
            return _buildSection(
              context,
              _board(
                taskProvider.achievementDefinitions,
                taskProvider.achievementProgress,
              ),
            );
          },
        );
      case ProfileAchievementsPreviewMode.publicProfile:
        if (dataState == AchievementPreviewDataState.loading ||
            dataState == AchievementPreviewDataState.unavailable) {
          return _buildSection(
            context,
            null,
            state: dataState,
            onRetry: onRetry,
          );
        }
        final progress = publicProgress ?? const <legacy.AchievementProgress>[];
        final definitions =
            publicDefinitions ?? const <backend.AchievementDefinition>[];
        if (definitions.isNotEmpty) {
          return _buildSection(
            context,
            _board(definitions, progress),
            state: dataState,
          );
        }
        // Progress without definitions: the drawing and that a milestone was
        // recorded, no name, count or rarity nobody has sent.
        final title =
            AppLocalizations.of(context)!.profileAchievementsProgressOnlyTitle;
        final recorded = _board(
          [
            for (final item in progress)
              backend.AchievementDefinition(
                code: item.achievementId,
                title: title,
                description: '',
                category: 'general',
                rarity: 'common',
                // Earned only when the record says so.
                requiredCount: item.isCompleted ? 1 : item.currentProgress + 1,
              ),
          ],
          progress,
        );
        return _buildSection(
          context,
          recorded,
          state: dataState,
          names: {for (final badge in recorded.badges) badge.code: title},
        );
    }
  }

  static BadgeBoard _board(
    List<backend.AchievementDefinition> definitions,
    List<legacy.AchievementProgress> progress,
  ) =>
      BadgeBoard.from(definitions, progress);

  Widget _buildSection(
    BuildContext context,
    BadgeBoard? board, {
    AchievementPreviewDataState state = AchievementPreviewDataState.ready,
    Map<String, String> names = const {},
    VoidCallback? onRetry,
  }) {
    final items = board?.preview(limit) ?? const <AchievementBadge>[];
    if (items.isEmpty &&
        !showWhenEmpty &&
        state != AchievementPreviewDataState.loading &&
        state != AchievementPreviewDataState.unavailable) {
      return const SizedBox.shrink();
    }

    final l10n = AppLocalizations.of(context)!;
    final type = KubusFamilyType.of(context);
    final failed = state == AchievementPreviewDataState.unavailable;
    final empty = !failed &&
        state != AchievementPreviewDataState.loading &&
        items.isEmpty;
    final content = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        _buildHeading(
          context,
          title: l10n.profileAchievementsPreviewTitle,
          showViewAll:
              mode == ProfileAchievementsPreviewMode.ownProfile && !failed,
          onViewAll: onViewAll ?? () => _openAchievementsPage(context),
        ),
        if (!failed && !empty) ...<Widget>[
          const SizedBox(height: KubusSpace.s8),
          KubusFamilyBrandText(
            l10n.profileAchievementsPreviewSubtitle,
            style: type.small,
          ),
        ],
        const SizedBox(height: KubusSpace.s13),
        if (state == AchievementPreviewDataState.loading)
          const InlineLoading(
            key: ValueKey<String>('profile-achievements-loading'),
            width: 40,
            height: 40,
          )
        else if (failed)
          Wrap(
            spacing: KubusSpace.s13,
            runSpacing: KubusSpace.s8,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: <Widget>[
              Text(l10n.commonDidNotLoad, style: type.small),
              if (onRetry != null)
                HomeLink(l10n.commonRetry, onRetry, start: true),
            ],
          )
        else if (empty)
          Text(l10n.userProfileAchievementsEmptyDescription, style: type.small)
        else
          Opacity(
            opacity: state == AchievementPreviewDataState.fallback ? 0.72 : 1,
            child: BadgeShelf(
              badges: items,
              unit: compact ? 12 : 14.4,
              showReward: true,
              names: names,
              bare: names.isNotEmpty,
            ),
          ),
      ],
    );

    final resolvedPadding = padding;
    if (resolvedPadding == null) return content;
    return Padding(
      padding: resolvedPadding,
      child: content,
    );
  }

  Widget _buildHeading(
    BuildContext context, {
    required String title,
    required bool showViewAll,
    required VoidCallback onViewAll,
  }) {
    return ProfileSectionHeading(
      title,
      action: showViewAll ? AppLocalizations.of(context)!.commonViewAll : null,
      onAction: onViewAll,
    );
  }

  void _openAchievementsPage(BuildContext context) {
    Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => const AchievementsPage()),
    );
  }
}
