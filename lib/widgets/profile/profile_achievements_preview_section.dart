import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../l10n/app_localizations.dart';
import '../../models/achievement_preview_data_state.dart';
import '../../models/achievement_progress.dart' as legacy;
import '../../models/achievements.dart' as backend;
import '../../providers/profile_provider.dart';
import '../../providers/task_provider.dart';
import '../../screens/web3/achievements/achievements_page.dart';
import '../../utils/design_tokens.dart';
import '../../widgets/achievement/badge_board.dart';
import '../../widgets/achievement/badge_cell.dart';
import '../../widgets/empty_state_card.dart';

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
          return _buildSection(context, null, state: dataState);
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
  }) {
    final items = board?.preview(limit) ?? const <AchievementBadge>[];
    if (items.isEmpty && !showWhenEmpty) return const SizedBox.shrink();

    final l10n = AppLocalizations.of(context)!;
    final content = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        Row(
          children: <Widget>[
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Text(
                    l10n.profileAchievementsPreviewTitle,
                    style: KubusTextStyles.detailCardTitle.copyWith(
                      color: Theme.of(context).colorScheme.onSurface,
                      fontSize: compact ? 17 : 20,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: KubusSpacing.xxs),
                  Text(
                    l10n.profileAchievementsPreviewSubtitle,
                    style: KubusTextStyles.detailCaption.copyWith(
                      color: Theme.of(context)
                          .colorScheme
                          .onSurface
                          .withValues(alpha: 0.68),
                    ),
                  ),
                ],
              ),
            ),
            if (mode == ProfileAchievementsPreviewMode.ownProfile)
              TextButton.icon(
                onPressed: onViewAll ?? () => _openAchievementsPage(context),
                icon: const Icon(Icons.arrow_forward, size: 18),
                label: Text(l10n.commonViewAll),
              ),
          ],
        ),
        SizedBox(height: compact ? KubusSpacing.md : KubusSpacing.lg),
        if (state == AchievementPreviewDataState.loading)
          _buildLoadingGrid(context)
        else if (state == AchievementPreviewDataState.unavailable)
          EmptyStateCard(
            title: l10n.profileAchievementsUnavailableTitle,
            description: l10n.profileAchievementsUnavailableDescription,
            icon: Icons.emoji_events_outlined,
          )
        else if (items.isEmpty)
          EmptyStateCard(
            title: l10n.profileAchievementsEmptyTitle,
            description: l10n.userProfileAchievementsEmptyDescription,
            icon: Icons.emoji_events_outlined,
          )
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

  void _openAchievementsPage(BuildContext context) {
    Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => const AchievementsPage()),
    );
  }

  Widget _buildLoadingGrid(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return LayoutBuilder(
      builder: (context, constraints) {
        final availableWidth = constraints.maxWidth;
        final minCardWidth = compact ? 132.0 : 156.0;
        final cardWidth = availableWidth < 420
            ? ((availableWidth - KubusSpacing.md) / 2)
            : minCardWidth;

        return Wrap(
          key: const ValueKey<String>('profile-achievements-loading'),
          spacing: KubusSpacing.md,
          runSpacing: KubusSpacing.md,
          children: List<Widget>.generate(3, (index) {
            return Container(
              width: cardWidth,
              height: compact ? 96 : 104,
              decoration: BoxDecoration(
                color: scheme.surfaceContainerHighest.withValues(alpha: 0.42),
                borderRadius: BorderRadius.circular(KubusRadius.md),
                border: Border.all(
                  color: scheme.outline.withValues(alpha: 0.08),
                ),
              ),
            );
          }),
        );
      },
    );
  }
}
