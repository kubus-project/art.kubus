import 'dart:async';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../l10n/app_localizations.dart';
import '../../providers/saved_items_provider.dart';
import '../../utils/design_tokens.dart';
import '../../utils/institution_saved_action.dart';
import '../common/kubus_stock_icon.dart';

/// The shared 48 dp save control for institution headers and other detail
/// surfaces. The state is owned by [SavedItemsProvider].
class InstitutionSaveButton extends StatefulWidget {
  const InstitutionSaveButton({
    super.key,
    required this.institutionId,
    required this.title,
    required this.returnRoute,
    required this.sourceScreen,
    this.subtitle,
    this.imageUrl,
  });

  final String institutionId;
  final String title;
  final String? subtitle;
  final String? imageUrl;
  final String returnRoute;
  final String sourceScreen;

  @override
  State<InstitutionSaveButton> createState() => _InstitutionSaveButtonState();
}

class _InstitutionSaveButtonState extends State<InstitutionSaveButton> {
  bool _isBusy = false;

  Future<void> _toggle() async {
    if (_isBusy) return;
    setState(() => _isBusy = true);
    try {
      await toggleInstitutionSavedWithAuth(
        context,
        institutionId: widget.institutionId,
        title: widget.title,
        subtitle: widget.subtitle,
        imageUrl: widget.imageUrl,
        returnRoute: widget.returnRoute,
        sourceScreen: widget.sourceScreen,
      );
    } finally {
      if (mounted) setState(() => _isBusy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final savedItems = context.watch<SavedItemsProvider>();
    final isSaved = savedItems.isInstitutionSaved(widget.institutionId);
    final label = isSaved
        ? l10n.institutionRemoveSavedActionTooltip
        : l10n.institutionSaveActionTooltip;
    final scheme = Theme.of(context).colorScheme;
    final VoidCallback? onPressed = _isBusy ? null : () => unawaited(_toggle());

    return Semantics(
      container: true,
      label: label,
      button: true,
      enabled: onPressed != null,
      onTap: onPressed,
      child: ExcludeSemantics(
        child: IconButton(
          key: const ValueKey<String>('institution_save_action_button'),
          tooltip: label,
          onPressed: onPressed,
          constraints: const BoxConstraints.tightFor(
            width: KubusSizes.iconActionSize,
            height: KubusSizes.iconActionSize,
          ),
          padding: EdgeInsets.zero,
          color: isSaved ? scheme.primary : scheme.onSurfaceVariant,
          icon:
              KubusStockIcon(isSaved ? Icons.bookmark : Icons.bookmark_border),
        ),
      ),
    );
  }
}
