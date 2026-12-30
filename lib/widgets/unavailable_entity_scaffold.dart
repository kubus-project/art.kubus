import 'package:flutter/material.dart';

import '../l10n/app_localizations.dart';
import '../utils/kubus_family_tokens.dart';
import 'navigation/kubus_island.dart';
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
    required this.reason,
    required this.onRetry,
    this.embedded = false,
    this.showAppBar = true,
    this.onOpenMap,
    this.scrolls = true,
  });

  final UnavailableEntityReason reason;
  final VoidCallback onRetry;
  final bool embedded;
  final bool showAppBar;

  /// Off when a real enclosing scroll view owns vertical movement.
  final bool scrolls;

  /// Where a record that is gone leads; the map tab by default.
  final VoidCallback? onOpenMap;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final Widget body;
    if (reason == UnavailableEntityReason.notFound) {
      body = PublicEntityNotFoundBody(
        sentence: l10n.activationActionTargetUnavailableToast,
        onOpenMap: onOpenMap,
        onAccountChanged: onRetry,
        showBack: !embedded && !showAppBar,
        scrolls: scrolls,
      );
    } else {
      final canBack = !embedded &&
          !showAppBar &&
          !KubusIslandScope.railHasBackOf(context) &&
          (Navigator.maybeOf(context)?.canPop() ?? false);
      body = Semantics(
        liveRegion: true,
        child: KubusStateSlot(
          scrolls: scrolls,
          child: KubusStateBody(
            title: l10n.stateReadFailedTitle,
            description: l10n.stateReadFailedSentence,
            actions: [
              KubusStateAction(
                label: l10n.commonRetry,
                onPressed: onRetry,
              ),
              if (canBack)
                KubusStateAction(
                  label: l10n.commonBack,
                  primary: false,
                  onPressed: () => Navigator.of(context).maybePop(),
                ),
            ],
          ),
        ),
      );
    }
    final Widget page;
    if (embedded) {
      page = body;
    } else {
      final ground = KubusFamilyColors.of(context).ground;
      page = Scaffold(
        backgroundColor: ground,
        appBar: showAppBar
            ? AppBar(
                backgroundColor: ground,
                surfaceTintColor: Colors.transparent,
                elevation: 0,
                scrolledUnderElevation: 0,
              )
            : null,
        body: body,
      );
    }
    return LayoutBuilder(
      builder: (context, constraints) {
        final available = constraints.hasBoundedWidth
            ? constraints.maxWidth
            : MediaQuery.sizeOf(context).width;
        final width =
            available < KubusGrid.widest ? available : KubusGrid.widest;
        return Align(
          alignment: AlignmentDirectional.topCenter,
          child: SizedBox(width: width, child: page),
        );
      },
    );
  }
}
