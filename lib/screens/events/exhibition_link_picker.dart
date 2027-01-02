import 'dart:async';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../l10n/app_localizations.dart';
import '../../models/artwork.dart';
import '../../models/event.dart';
import '../../models/exhibition.dart';
import '../../providers/artwork_provider.dart';
import '../../providers/collab_provider.dart';
import '../../providers/events_provider.dart';
import '../../providers/exhibitions_provider.dart';
import '../../providers/profile_provider.dart';
import '../../services/account_identity.dart';
import '../../utils/wallet_utils.dart';
import '../../utils/artwork_author_key.dart';
import '../../utils/kubus_family_tokens.dart';
import '../../widgets/glass_components.dart'
    show showKubusDialog, KubusAlertDialog;
import '../../widgets/common/kubus_check_square.dart';
import '../../widgets/common/kubus_family_brand.dart';
import '../../widgets/common/kubus_pressable.dart';

/// The picker proposes only eligible records. The API authorizes the link.
Future<List<KubusEvent>> pickExhibitionEvents(BuildContext context,
    {required Set<String> excluded,
    void Function(Route<dynamic>?)? onRouteOpened}) async {
  final l10n = AppLocalizations.of(context)!;
  final events = context.read<EventsProvider>();
  return _pickMany(context,
      onRouteOpened: onRouteOpened,
      read: () async {
        final epoch = AccountIdentity.accountEpoch;
        final accountId =
            context.read<ProfileProvider>().currentUser?.accountId;
        await events.loadManaged(accountId: accountId);
        if (!context.mounted || epoch != AccountIdentity.accountEpoch) {
          return null;
        }
        if (events.managedState != ManagedEventsState.ready) {
          throw StateError('Managed events did not load.');
        }
        return events.managedEvents
            .where((event) => !excluded.contains(event.id))
            .toList();
      },
      title: l10n.selectEventsDialogTitle,
      emptyMessage: l10n.exhibitionCreatorNoEventsToLink,
      id: (e) => e.id,
      label: (e) => e.title);
}

/// Reads all managed exhibitions and offers the unlinked ones.
Future<List<Exhibition>> pickEventExhibitions(BuildContext context,
    {required Set<String> excluded,
    bool opaque = false,
    void Function(Route<dynamic>?)? onRouteOpened}) {
  final l10n = AppLocalizations.of(context)!;
  return _pickMany(context,
      onRouteOpened: onRouteOpened,
      opaque: opaque,
      read: () => _readManagedExhibitions(context, excluded),
      title: l10n.selectExhibitionsDialogTitle,
      emptyMessage: l10n.eventCreatorNoExhibitionsToLink,
      id: (exhibition) => exhibition.id,
      label: (exhibition) => exhibition.title);
}

Future<List<Exhibition>?> _readManagedExhibitions(
  BuildContext context,
  Set<String> excluded,
) async {
  final provider = context.read<ExhibitionsProvider>();
  final epoch = AccountIdentity.accountEpoch;
  const limit = 20;
  var offset = 0;
  final byId = <String, Exhibition>{};
  while (true) {
    final page = await provider.loadMyExhibitionsPage(
      limit: limit,
      offset: offset,
    );
    if (!context.mounted ||
        epoch != AccountIdentity.accountEpoch ||
        page == null) {
      return null;
    }
    final previousCount = byId.length;
    for (final exhibition in page) {
      byId[exhibition.id] = exhibition;
    }
    if (page.length < limit || byId.length == previousCount) break;
    offset += page.length;
  }
  return byId.values
      .where((exhibition) => !excluded.contains(exhibition.id))
      .toList();
}

Future<List<Artwork>> pickExhibitionArtworks(BuildContext context,
    {String? exhibitionId,
    required Set<String> excluded,
    void Function(Route<dynamic>?)? onRouteOpened}) async {
  final l10n = AppLocalizations.of(context)!;
  final provider = context.read<ArtworkProvider>();
  return _pickMany(context,
      onRouteOpened: onRouteOpened,
      read: () async {
        final epoch = AccountIdentity.accountEpoch;
        final self = context.read<ProfileProvider>().currentUser;
        final accountIds = <String>{};
        final wallets = <String>{};
        final memberWallets = <String>{};
        final ownLibrary = ArtworkAuthorKey.resolve(
          walletAddress: self?.walletAddress,
          accountId: self?.accountId,
        );
        final accountId = self?.accountId?.trim() ?? '';
        if (accountId.isNotEmpty) accountIds.add(accountId);
        final ownWallet = WalletUtils.canonical(self?.walletAddress);
        if (ownWallet.isNotEmpty) wallets.add(ownWallet);

        if (exhibitionId != null) {
          final collab = context.read<CollabProvider>();
          await collab.loadCollaborators('exhibitions', exhibitionId);
          if (!context.mounted || epoch != AccountIdentity.accountEpoch) {
            return null;
          }
          for (final member
              in collab.collaboratorsFor('exhibitions', exhibitionId)) {
            if (member.userId.trim().isNotEmpty) {
              accountIds.add(member.userId.trim());
            }
            final wallet = WalletUtils.canonical(member.user?.walletAddress);
            if (wallet.isNotEmpty) {
              wallets.add(wallet);
              if (wallet != ownWallet) memberWallets.add(wallet);
            }
          }
        }

        // Other members' works come from the shared list, the signed-in
        // member's own from their library.
        final readShared = (exhibitionId != null || ownLibrary == null) &&
            provider.artworks.isEmpty;
        if (readShared) await provider.loadArtworks(refresh: true);
        final sharedReadFailed = readShared && provider.artworksReadFailed;
        // Another member's public works are read by their wallet: the shared
        // list holds only the newest works of everyone. It still serves the
        // members without one.
        for (final wallet in memberWallets) {
          await provider.loadArtworksForWallet(
            wallet,
            force: true,
            includePrivateForWallet: false,
          );
          if (!context.mounted || epoch != AccountIdentity.accountEpoch) {
            return null;
          }
        }
        if (ownLibrary != null) {
          // Forced: a failed account read is remembered as an empty library.
          await provider.loadArtworksForAuthor(ownLibrary, force: true);
        }
        if (!context.mounted || epoch != AccountIdentity.accountEpoch) {
          return null;
        }
        final ownReadFailed = ownLibrary != null &&
            (provider.authorListErrorFor(ownLibrary) != null ||
                (ownWallet.isNotEmpty &&
                    provider.walletArtworksReadFailed(ownWallet)));
        final memberReadFailed =
            memberWallets.any(provider.walletArtworksReadFailed);
        if (sharedReadFailed || ownReadFailed || memberReadFailed) {
          throw StateError('Artworks did not load.');
        }
        return provider.artworks.where((art) {
          final meta = art.metadata ?? const <String, dynamic>{};
          final creator =
              (meta['creatorId'] ?? meta['creator_id'])?.toString().trim();
          final wallet = WalletUtils.canonical(art.walletAddress ??
              (meta['walletAddress'] ?? meta['wallet_address'])?.toString());
          return !excluded.contains(art.id) &&
              (accountIds.contains(creator) || wallets.contains(wallet));
        }).toList();
      },
      title: l10n.exhibitionDetailAddArtworksDialogTitle,
      emptyMessage: l10n.exhibitionDetailNoArtworksAvailableToLinkToast,
      id: (art) => art.id,
      label: (art) => art.title,
      subtitle: (art) => art.artist);
}

Future<List<T>> _pickMany<T>(BuildContext context,
    {required Future<List<T>?> Function() read,
    required String title,
    required String emptyMessage,
    required String Function(T) id,
    required String Function(T) label,
    String Function(T)? subtitle,
    bool opaque = false,
    void Function(Route<dynamic>?)? onRouteOpened}) async {
  final l10n = AppLocalizations.of(context)!;
  final selected = <String>{};
  var candidates = <T>[];
  var loading = true;
  var failed = false;
  var readStarted = false;

  Future<void> readCandidates(
    BuildContext dialogContext,
    StateSetter update,
  ) async {
    update(() {
      loading = true;
      failed = false;
      candidates = <T>[];
      selected.clear();
    });
    try {
      final result = await read();
      if (!dialogContext.mounted) return;
      if (result == null) {
        // A dialog on its way out must not take the page under it along.
        if (ModalRoute.of(dialogContext)?.isCurrent ?? false) {
          Navigator.of(dialogContext).pop(<T>[]);
        }
        return;
      }
      update(() {
        candidates = result;
        loading = false;
      });
    } catch (_) {
      if (!dialogContext.mounted) return;
      update(() {
        loading = false;
        failed = true;
      });
    }
  }

  final result = await showKubusDialog<List<T>>(
      context: context,
      useBackdropFilterOverride: !opaque,
      builder: (dialogContext) {
        onRouteOpened?.call(ModalRoute.of(dialogContext));
        return StatefulBuilder(builder: (context, update) {
          if (!readStarted) {
            readStarted = true;
            WidgetsBinding.instance.addPostFrameCallback((_) {
              if (dialogContext.mounted) {
                unawaited(readCandidates(dialogContext, update));
              }
            });
          }
          return KubusAlertDialog(
              opaque: opaque,
              title: Text(title),
              content: SizedBox(
                width: 520,
                child: loading || failed || candidates.isEmpty
                    ? Text(
                        loading
                            ? l10n.commonLoading
                            : failed
                                ? l10n.commonDidNotLoad
                                : emptyMessage,
                      )
                    : ListView.builder(
                        shrinkWrap: true,
                        itemCount: candidates.length,
                        itemBuilder: (_, index) {
                          final item = candidates[index], itemId = id(item);
                          final detail = subtitle?.call(item);
                          final isSelected = selected.contains(itemId);
                          final type = KubusFamilyType.of(context);
                          final colors = KubusFamilyColors.of(context);
                          void toggle() => update(() {
                                if (isSelected) {
                                  selected.remove(itemId);
                                } else {
                                  selected.add(itemId);
                                }
                              });
                          return KubusPressable(
                            label: [
                              label(item),
                              if (detail != null && detail.isNotEmpty) detail,
                            ].join(', '),
                            selected: isSelected,
                            onPressed: toggle,
                            focusGap: 0,
                            child: ConstrainedBox(
                              constraints: const BoxConstraints(
                                minHeight: KubusSpace.s55,
                              ),
                              child: Padding(
                                padding: const EdgeInsets.symmetric(
                                  vertical: KubusSpace.s8,
                                ),
                                child: Row(
                                  children: [
                                    ExcludeSemantics(
                                      child: KubusCheckSquare(
                                        value: isSelected,
                                      ),
                                    ),
                                    const SizedBox(width: KubusSpace.s13),
                                    Expanded(
                                      child: Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        mainAxisAlignment:
                                            MainAxisAlignment.center,
                                        children: [
                                          KubusFamilyBrandText(
                                            label(item),
                                            style: type.rowTitle.copyWith(
                                              color: colors.ink,
                                            ),
                                            maxLines: 2,
                                            overflow: TextOverflow.ellipsis,
                                          ),
                                          if (detail != null &&
                                              detail.isNotEmpty)
                                            KubusFamilyBrandText(
                                              detail,
                                              style: type.small.copyWith(
                                                color: colors.secondary,
                                              ),
                                              maxLines: 1,
                                              overflow: TextOverflow.ellipsis,
                                            ),
                                        ],
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          );
                        }),
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.pop(dialogContext, <T>[]),
                  child: Text(l10n.commonCancel),
                ),
                if (failed)
                  TextButton(
                    onPressed: () => unawaited(
                      readCandidates(dialogContext, update),
                    ),
                    child: Text(l10n.commonRetry),
                  )
                else if (!loading && candidates.isNotEmpty)
                  FilledButton(
                    onPressed: selected.isEmpty
                        ? null
                        : () => Navigator.pop(
                              dialogContext,
                              candidates
                                  .where((item) => selected.contains(id(item)))
                                  .toList(),
                            ),
                    child: Text(l10n.commonLink),
                  ),
              ]);
        });
      });
  return result ?? <T>[];
}
