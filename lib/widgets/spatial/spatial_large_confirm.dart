import 'package:flutter/material.dart';

import '../../l10n/app_localizations.dart';
import '../../models/kubus_node_models.dart';
import '../../utils/node_state_presentation.dart';
import '../common/kubus_account_watch.dart';
import '../common/kubus_whole_words.dart';
import '../glass_components.dart';

/// Asks before a large download. True when the visitor continues.
Future<bool> showLargeSpatialConfirm(
    BuildContext context, SpatialVariant variant) async {
  final l10n = AppLocalizations.of(context)!;
  final confirmed = await showAccountDialog<bool>(
    context: context,
    builder: (dialogContext) => KubusAlertDialog(
      title: KubusWholeWords(
        child: Text(variant.role == 'spatial_archive'
            ? l10n.spatialArchiveConfirmTitle
            : l10n.spatialFullConfirmTitle),
      ),
      content: Text(
        variant.sizeBytes > 0
            ? l10n.spatialArchiveConfirmBody(NodeStatePresentation.formatBytes(
                variant.sizeBytes,
                locale: l10n.localeName))
            : l10n.spatialArchiveConfirmBodyUnknownSize,
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(dialogContext).pop(false),
          child: Text(l10n.commonCancel),
        ),
        FilledButton(
          child: Text(l10n.commonContinue),
          onPressed: () => Navigator.of(dialogContext).pop(true),
        ),
      ],
    ),
  );
  return confirmed == true;
}
