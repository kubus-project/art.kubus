import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../l10n/app_localizations.dart';
import '../providers/collab_provider.dart';
import '../providers/main_tab_provider.dart';
import '../providers/notification_provider.dart';
import '../screens/desktop/desktop_shell_scope.dart';
import '../utils/kubus_family_tokens.dart';
import 'common/kubus_account_watch.dart';
import 'navigation/kubus_page.dart';
import 'navigation/kubus_place.dart';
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

/// The page of a record that is not there, the same for every kind of record:
/// one Back, the word "Oops." where the record is gone, and the words on the
/// page's reading edge, where every family page has them.
class UnavailableEntityScaffold extends StatelessWidget {
  const UnavailableEntityScaffold({
    super.key,
    required this.reason,
    required this.onRetry,
    required this.place,
    this.embedded = false,
    this.onBack,
    this.onOpenMap,
    this.island = true,
  });

  final UnavailableEntityReason reason;
  final VoidCallback onRetry;

  /// The place the record belongs to: the one the island marks.
  final KubusPlace place;

  /// An enclosing panel has the menu and, unless [onBack] is given, Back.
  final bool embedded;
  final VoidCallback? onBack;

  /// Where a record that is gone leads; the map tab by default.
  final VoidCallback? onOpenMap;

  /// Off where another bar stands at the bottom.
  final bool island;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final gone = reason == UnavailableEntityReason.notFound;
    final hosted = DesktopPagePresentation.maybeOf(context);
    final page = KubusPage(
      title: l10n.goneTitle,
      showTitle: gone,
      place: place,
      embedded: embedded || hosted != null,
      onBack: onBack ?? hosted?.onBack,
      island: island &&
          context.read<MainTabProvider?>() != null &&
          context.read<NotificationProvider?>() != null &&
          context.read<CollabProvider?>() != null,
      slivers: [
        SliverToBoxAdapter(
          child: Builder(
            builder: (context) => Semantics(
              container: true,
              liveRegion: true,
              child: Align(
                alignment: AlignmentDirectional.topStart,
                heightFactor: 1,
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 560),
                  child: gone
                      ? PublicEntityNotFoundWords(
                          sentence: l10n.activationActionTargetUnavailableToast,
                          onOpenMap: onOpenMap,
                        )
                      : Padding(
                          // Under Back, as a title's content stands under it.
                          padding: EdgeInsets.only(
                            top: KubusGrid.of(context).isDesktop
                                ? 0
                                : KubusSpace.s34,
                          ),
                          child: KubusStateBody(
                            title: l10n.stateReadFailedTitle,
                            description: l10n.stateReadFailedSentence,
                            actions: [
                              KubusStateAction(
                                label: l10n.commonRetry,
                                onPressed: onRetry,
                              ),
                            ],
                          ),
                        ),
                ),
              ),
            ),
          ),
        ),
      ],
    );
    // It may be the new account's to see.
    return gone
        ? KubusAccountWatch(onChanged: (_, __) => onRetry(), child: page)
        : page;
  }
}
