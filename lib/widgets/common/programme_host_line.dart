import 'dart:async';

import 'package:flutter/material.dart';

import '../../l10n/app_localizations.dart';
import '../../models/event.dart';
import '../../utils/kubus_family_tokens.dart';
import '../../utils/user_profile_navigation.dart';

/// "Hosted by {name}" on the event and exhibition pages. The name is a link
/// when there is a profile to open, otherwise plain text.
class ProgrammeHostLine extends StatelessWidget {
  const ProgrammeHostLine({
    super.key,
    required this.host,
    this.includeLabel = true,
  });

  final UserSummaryDto host;
  final bool includeLabel;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final colors = KubusFamilyColors.of(context);
    final style =
        KubusFamilyType.of(context).body.copyWith(fontWeight: FontWeight.w400);
    final name = host.displayName ?? host.username ?? l10n.commonUnknown;
    final wallet = host.walletAddress?.trim() ?? '';
    final userId = wallet.isNotEmpty ? wallet : host.id.trim();
    // The localized sentence around the name, wherever the language puts it.
    final around = l10n.exhibitionDetailHostedBy('\u0000').split('\u0000');
    final nameText = Text(
      name,
      style: userId.isEmpty
          ? style.copyWith(color: colors.ink)
          : style.copyWith(
              color: colors.active,
              decoration: TextDecoration.underline,
              decorationColor: colors.active,
            ),
    );
    return MergeSemantics(
      child: Wrap(
        crossAxisAlignment: WrapCrossAlignment.center,
        spacing: 4,
        children: [
          if (includeLabel && around.first.trim().isNotEmpty)
            Text(around.first.trim(), style: style),
          if (userId.isEmpty)
            nameText
          else
            TextButton(
              key: const ValueKey<String>('programme-host-link'),
              style: TextButton.styleFrom(
                padding: EdgeInsets.zero,
                minimumSize: const Size(48, 48),
                alignment: AlignmentDirectional.centerStart,
                shape: const RoundedRectangleBorder(),
              ),
              onPressed: () => unawaited(UserProfileNavigation.open(
                context,
                userId: userId,
                username: host.username,
              )),
              child: nameText,
            ),
          if (includeLabel && around.last.trim().isNotEmpty)
            Text(around.last.trim(), style: style),
        ],
      ),
    );
  }
}
