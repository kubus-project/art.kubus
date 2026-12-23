import 'package:flutter/material.dart';

import '../../config/config.dart';
import '../../features/web3/web3_entry_gate.dart';
import '../../l10n/app_localizations.dart';
import '../../models/achievements.dart' as backend;
import '../../utils/kubus_family_tokens.dart';

import '../kubus_snackbar.dart';
import 'badge_copy.dart';
import 'badge_drawing.dart';
import 'badge_models.dart';

/// The unlock message: the badge's own drawing, its name, and the KUB8 amount
/// only with web3 on and an amount above zero.
class BadgeUnlockedMessage extends StatelessWidget {
  const BadgeUnlockedMessage({
    super.key,
    required this.badge,
    this.others = 0,
  });

  final backend.UserAchievement badge;

  /// Badges unlocked by the same act beside this one.
  final int others;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final name = badgeTitle(l10n, badge.code, badge.title);
    final extra = others > 0 ? ' +$others' : '';
    final amount = badge.kub8Reward.round();
    final text = AppConfig.web3Enabled && amount > 0
        ? l10n.communityAchievementUnlockedToast(
            name, extra, amount, badge.rewardCurrency)
        : l10n.badgeUnlockedToast(name, extra);
    return Row(
      children: [
        // The message stands on its own ground; the drawing keeps the page's.
        ColoredBox(
          color: KubusFamilyColors.of(context).ground,
          child: BadgeDrawing(
            code: badge.code,
            category: badge.category,
            steps: badgeSteps(badge.rarity),
            unit: 8,
            earned: true,
            arriving: true,
          ),
        ),
        const SizedBox(width: KubusSpace.s13),
        Expanded(child: Text(text)),
      ],
    );
  }
}

/// Says that badges were unlocked. A store build says nothing about a badge of
/// editions or trading.
void showBadgeUnlocked(
  BuildContext context,
  List<backend.UserAchievement> unlocked, {
  required VoidCallback onView,
}) {
  final shown = unlocked
      .where((b) => Web3EntryGate.canShowAchievement(
            b.code,
            category: b.category,
            title: b.title,
            description: b.description,
          ))
      .toList();
  if (shown.isEmpty) return;
  final l10n = AppLocalizations.of(context)!;
  ScaffoldMessenger.of(context).showKubusSnackBar(
    SnackBar(
      content:
          BadgeUnlockedMessage(badge: shown.first, others: shown.length - 1),
      action: SnackBarAction(
        label: l10n.communityViewAchievementsAction,
        onPressed: onView,
      ),
    ),
  );
}
