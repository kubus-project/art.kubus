import 'dart:async';

import 'package:flutter/material.dart';

import '../../../l10n/app_localizations.dart';
import '../../navigation/kubus_island.dart';
import '../../states/kubus_product_states.dart';
import '../../public_entity_not_found_body.dart';

/// A maker's page this person may not open: it says so, and always leaves a
/// way on, also when the page was opened from an address.
class CreatorNoAccess extends StatelessWidget {
  const CreatorNoAccess({super.key, required this.hosted});

  /// The shell around the page draws its own Back.
  final bool hosted;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final canGoBack = !hosted &&
        !KubusIslandScope.railHasBackOf(context) &&
        (Navigator.maybeOf(context)?.canPop() ?? false);
    return KubusStateSlot(
      child: KubusStateBody(
        title: l10n.statePermissionTitle,
        description: l10n.statePermissionDescription,
        actions: [
          KubusStateAction(
            label: l10n.commonOpenMap,
            onPressed: () => PublicEntityNotFoundBody.openMap(context),
          ),
          if (canGoBack)
            KubusStateAction(
              label: l10n.commonBack,
              primary: false,
              onPressed: () => unawaited(Navigator.of(context).maybePop()),
            ),
        ],
      ),
    );
  }
}
