import 'package:flutter/material.dart';

import '../../utils/design_tokens.dart';
import 'detail_shell_tokens.dart';
import '../common/kubus_stock_icon.dart';

/// Represents a single action in [DetailActionsRow].
class DetailAction {
  final String label;
  final IconData? icon;
  final VoidCallback? onPressed;
  final bool isActive;
  final Color? activeColor;

  const DetailAction({
    required this.label,
    this.icon,
    this.onPressed,
    this.isActive = false,
    this.activeColor,
  });
}

/// A row of action buttons with consistent styling.
class DetailActionsRow extends StatelessWidget {
  final List<DetailAction> actions;
  final double spacing;
  final bool expanded;

  const DetailActionsRow({
    super.key,
    required this.actions,
    this.spacing = DetailSpacing.sm,
    this.expanded = false,
  });

  @override
  Widget build(BuildContext context) {
    if (expanded) {
      return Row(
        children: actions
            .map((action) => Expanded(
                  child: Padding(
                    padding: EdgeInsets.symmetric(horizontal: spacing / 2),
                    child: _buildActionButton(context, action),
                  ),
                ))
            .toList(),
      );
    }

    return Wrap(
      spacing: spacing,
      runSpacing: spacing,
      alignment: WrapAlignment.start,
      children:
          actions.map((action) => _buildActionButton(context, action)).toList(),
    );
  }

  Widget _buildActionButton(BuildContext context, DetailAction action) {
    final scheme = Theme.of(context).colorScheme;
    final activeColor = action.activeColor ?? scheme.error;

    final buttonStyle = ElevatedButton.styleFrom(
      padding: const EdgeInsets.symmetric(
        horizontal: DetailSpacing.lg,
        vertical: DetailSpacing.md,
      ),
      backgroundColor: action.isActive
          ? activeColor.withValues(alpha: 0.12)
          : scheme.surfaceContainerHighest,
      foregroundColor: action.isActive ? activeColor : scheme.onSurface,
      elevation: 0,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(KubusRadius.md),
        side: BorderSide(
          color: action.isActive
              ? activeColor.withValues(alpha: 0.3)
              : scheme.outline.withValues(alpha: 0.15),
        ),
      ),
    );

    if (action.icon != null) {
      return ElevatedButton.icon(
        onPressed: action.onPressed,
        icon: KubusStockIcon(action.icon, size: 18),
        label: Text(
          action.label,
          style: KubusTextStyles.navMetaLabel.copyWith(
            fontWeight: FontWeight.w600,
          ),
        ),
        style: buttonStyle,
      );
    }

    return ElevatedButton(
      onPressed: action.onPressed,
      style: buttonStyle,
      child: Text(
        action.label,
        style: KubusTextStyles.navMetaLabel.copyWith(
          fontWeight: FontWeight.w600,
        ),
      ),
    );
  }
}
