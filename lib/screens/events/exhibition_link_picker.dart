import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../l10n/app_localizations.dart';
import '../../models/artwork.dart';
import '../../models/event.dart';
import '../../providers/artwork_provider.dart';
import '../../providers/collab_provider.dart';
import '../../providers/events_provider.dart';
import '../../providers/profile_provider.dart';
import '../../utils/wallet_utils.dart';
import '../../utils/artwork_author_key.dart';
import '../../widgets/glass_components.dart'
    show showKubusDialog, KubusAlertDialog;
import '../../widgets/kubus_snackbar.dart';

/// The picker proposes only eligible records. The API authorizes the link.
Future<List<KubusEvent>> pickExhibitionEvents(BuildContext context,
    {required Set<String> excluded,
    void Function(Route<dynamic>?)? onRouteOpened}) async {
  final l10n = AppLocalizations.of(context)!;
  final events = context.read<EventsProvider>();
  if (!events.initialized) {
    try {
      await events.initialize();
    } catch (_) {/* Use any already loaded events. */}
  }
  if (!context.mounted) return [];
  const roles = {'owner', 'admin', 'publisher', 'editor', 'curator'};
  return _pickMany(context,
      onRouteOpened: onRouteOpened,
      candidates: events.events
          .where((e) =>
              !excluded.contains(e.id) &&
              roles.contains(e.myRole?.trim().toLowerCase()))
          .toList(),
      title: l10n.selectEventsDialogTitle,
      emptyMessage: l10n.exhibitionCreatorNoEventsToLink,
      id: (e) => e.id,
      label: (e) => e.title);
}

Future<List<Artwork>> pickExhibitionArtworks(BuildContext context,
    {String? exhibitionId,
    required Set<String> excluded,
    void Function(Route<dynamic>?)? onRouteOpened}) async {
  final l10n = AppLocalizations.of(context)!;
  final provider = context.read<ArtworkProvider>();
  final accountIds = <String>{};
  final wallets = <String>{};
  ArtworkAuthorKey? ownLibrary;
  if (exhibitionId == null) {
    final self = context.read<ProfileProvider>().currentUser;
    ownLibrary = ArtworkAuthorKey.resolve(
        walletAddress: self?.walletAddress, accountId: self?.accountId);
    final id = self?.accountId;
    if (id != null && id.isNotEmpty) accountIds.add(id);
    final wallet = WalletUtils.canonical(self?.walletAddress);
    if (wallet.isNotEmpty) wallets.add(wallet);
  } else {
    final collab = context.read<CollabProvider>();
    try {
      await collab.loadCollaborators('exhibitions', exhibitionId);
    } catch (_) {
      // Existing member data remains eligible for the server-checked selection.
    }
    if (!context.mounted) return [];
    for (final member in collab.collaboratorsFor('exhibitions', exhibitionId)) {
      if (member.userId.trim().isNotEmpty) accountIds.add(member.userId.trim());
      final wallet = WalletUtils.canonical(member.user?.walletAddress);
      if (wallet.isNotEmpty) wallets.add(wallet);
    }
  }
  try {
    if (ownLibrary != null) {
      await provider.loadArtworksForAuthor(ownLibrary);
    } else if (provider.artworks.isEmpty) {
      await provider.loadArtworks(refresh: true);
    }
  } catch (_) {
    // Present the eligible records already loaded by the provider.
  }
  if (!context.mounted) return [];
  final artworks = provider.artworks.where((art) {
    final meta = art.metadata ?? const <String, dynamic>{};
    final creator =
        (meta['creatorId'] ?? meta['creator_id'])?.toString().trim();
    final wallet = WalletUtils.canonical(art.walletAddress ??
        (meta['walletAddress'] ?? meta['wallet_address'])?.toString());
    return !excluded.contains(art.id) &&
        (accountIds.contains(creator) || wallets.contains(wallet));
  }).toList();
  return _pickMany(context,
      onRouteOpened: onRouteOpened,
      candidates: artworks,
      title: l10n.exhibitionDetailAddArtworksDialogTitle,
      emptyMessage: l10n.exhibitionDetailNoArtworksAvailableToLinkToast,
      id: (art) => art.id,
      label: (art) => art.title,
      subtitle: (art) => art.artist);
}

Future<List<T>> _pickMany<T>(BuildContext context,
    {required List<T> candidates,
    required String title,
    required String emptyMessage,
    required String Function(T) id,
    required String Function(T) label,
    String Function(T)? subtitle,
    void Function(Route<dynamic>?)? onRouteOpened}) async {
  if (candidates.isEmpty) {
    ScaffoldMessenger.of(context)
        .showKubusSnackBar(SnackBar(content: Text(emptyMessage)));
    return [];
  }
  final l10n = AppLocalizations.of(context)!;
  final selected = <String>{};
  final confirmed = await showKubusDialog<bool>(
      context: context,
      builder: (dialogContext) {
        onRouteOpened?.call(ModalRoute.of(dialogContext));
        return StatefulBuilder(
            builder: (context, update) => KubusAlertDialog(
                    title: Text(title),
                    content: SizedBox(
                        width: 520,
                        child: ListView.builder(
                            shrinkWrap: true,
                            itemCount: candidates.length,
                            itemBuilder: (_, index) {
                              final item = candidates[index], itemId = id(item);
                              final detail = subtitle?.call(item);
                              return CheckboxListTile(
                                  value: selected.contains(itemId),
                                  title: Text(label(item)),
                                  subtitle: detail == null || detail.isEmpty
                                      ? null
                                      : Text(detail),
                                  controlAffinity:
                                      ListTileControlAffinity.leading,
                                  onChanged: (checked) => update(() {
                                        if (checked == true) {
                                          selected.add(itemId);
                                        } else {
                                          selected.remove(itemId);
                                        }
                                      }));
                            })),
                    actions: [
                      TextButton(
                          onPressed: () => Navigator.pop(dialogContext, false),
                          child: Text(l10n.commonCancel)),
                      FilledButton(
                          onPressed: selected.isEmpty
                              ? null
                              : () => Navigator.pop(dialogContext, true),
                          child: Text(l10n.commonLink)),
                    ]));
      });
  return confirmed == true
      ? candidates.where((item) => selected.contains(id(item))).toList()
      : [];
}
