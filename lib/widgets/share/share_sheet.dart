import 'package:art_kubus/config/config.dart';
import 'package:art_kubus/l10n/app_localizations.dart';
import 'package:art_kubus/services/share/share_types.dart';
import 'package:flutter/material.dart';

import '../common/kubus_sheet.dart';

/// The ways to share, one row each. `showKubusSheet` gives it its title.
class ShareSheet extends StatelessWidget {
  const ShareSheet({
    super.key,
    required this.target,
    required this.onActionSelected,
  });

  final ShareTarget target;
  final Future<void> Function(ShareAction action) onActionSelected;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    KubusOptionRow row(String label, ShareAction action) => KubusOptionRow(
          label: label,
          onTap: () => onActionSelected(action),
        );
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        row(l10n.shareOptionCreatePost, ShareAction.createPost),
        if (AppConfig.isFeatureEnabled('messaging'))
          row(l10n.shareOptionSendMessage, ShareAction.sendMessage),
        row(l10n.shareOptionShareExternal, ShareAction.shareExternal),
        row(l10n.postDetailCopyLink, ShareAction.copyLink),
      ],
    );
  }
}
