import 'package:flutter/material.dart';

import '../../l10n/app_localizations.dart';
import '../home/home_parts.dart';
import '../../utils/kubus_family_tokens.dart';
import 'security_method_row.dart';

/// What destroys, last on the page. Every action here asks first.
class SecurityDangerZone extends StatelessWidget {
  const SecurityDangerZone({
    super.key,
    required this.rows,
  });

  final List<SecurityMethodRow> rows;

  @override
  Widget build(BuildContext context) {
    if (rows.isEmpty) return const SizedBox.shrink();
    final l10n = AppLocalizations.of(context)!;
    return Column(
      key: const ValueKey('security-danger-zone'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        HomeHeading(l10n.settingsDangerZoneSectionTitle),
        const SizedBox(height: KubusSpace.s8),
        ...rows,
      ],
    );
  }
}
