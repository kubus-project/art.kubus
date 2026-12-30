import 'package:flutter/material.dart';

import '../l10n/app_localizations.dart';
import '../utils/kubus_family_tokens.dart';
import 'public_entity_not_found_body.dart';
import 'states/kubus_product_states.dart';

/// Why a detail screen has no entity to show.
enum UnavailableEntityReason {
  /// The service answered that the entity does not exist (404 or 410): removed,
  /// made private, or a stale link.
  notFound,

  /// Anything else: a transport failure, an outage, or an empty fallback
  /// snapshot. The entity may well exist, so this is never reported as removed.
  loadFailed,
}

/// What a detail screen shows once its fetch has settled without an entity: an
/// honest statement of why and a retry, instead of an empty page with Save and
/// Share that look usable.
class UnavailableEntityScaffold extends StatelessWidget {
  const UnavailableEntityScaffold({
    super.key,
    required this.entityLabel,
    required this.reason,
    required this.onRetry,
    this.publicEntityView = false,
    this.showAppBar = true,
    this.showBack = true,
    this.onOpenMap,
  });

  /// The entity kind shown as the title, for example "Event".
  final String entityLabel;
  final UnavailableEntityReason reason;
  final VoidCallback onRetry;
  final bool publicEntityView;
  final bool showAppBar;

  /// Off where the page around it already has Back; the bar here has its own.
  final bool showBack;

  /// Where a record that is gone leads; the map tab by default.
  final VoidCallback? onOpenMap;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final ground = KubusFamilyColors.of(context).ground;
    final title = KubusFamilyType.of(context).rowTitle;
    return Scaffold(
      backgroundColor: ground,
      appBar: showAppBar
          ? AppBar(
              backgroundColor: ground,
              surfaceTintColor: Colors.transparent,
              elevation: 0,
              scrolledUnderElevation: 0,
              title: publicEntityView ? null : Text(entityLabel, style: title),
            )
          : null,
      body: reason == UnavailableEntityReason.notFound
          // Gone or private: trying again cannot help, the map can.
          ? PublicEntityNotFoundBody(
              showBack: showBack && !showAppBar,
              sentence: l10n.activationActionTargetUnavailableToast,
              onOpenMap: onOpenMap,
              onAccountChanged: onRetry,
            )
          // The read failed; the record may well be there.
          : KubusStateView(
              kind: KubusFailureKind.server,
              title: l10n.stateReadFailedTitle,
              description: l10n.entityUnavailableBody,
              onRetry: onRetry,
              onBack: showBack &&
                      !showAppBar &&
                      (Navigator.maybeOf(context)?.canPop() ?? false)
                  ? () => Navigator.of(context).maybePop()
                  : null,
            ),
    );
  }
}
