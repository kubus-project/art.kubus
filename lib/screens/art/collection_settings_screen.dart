import 'dart:async';
import 'dart:typed_data';

import 'package:art_kubus/l10n/app_localizations.dart';
import 'package:art_kubus/widgets/glass_components.dart';
import 'package:art_kubus/widgets/kubus_snackbar.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../config/config.dart';
import '../../features/web3/web3_entry_gate.dart';
import '../../models/artwork.dart';
import '../../models/collection_record.dart';
import '../../providers/artwork_provider.dart';
import '../../providers/collections_provider.dart';
import '../../providers/profile_provider.dart';
import '../../providers/wallet_provider.dart';
import '../../services/share/share_service.dart';
import '../../services/share/share_types.dart';
import '../../utils/artwork_authorship.dart';
import '../../utils/creator_shell_navigation.dart';
import '../../utils/kubus_color_roles.dart';
import '../../utils/kubus_family_tokens.dart';
import '../../utils/media_url_resolver.dart';
import '../../utils/wallet_utils.dart';
import '../../widgets/collaboration_panel.dart';
import '../../widgets/common/kubus_cached_image.dart';
import '../../widgets/common/kubus_family_brand.dart';
import '../../widgets/common/kubus_icon.dart';
import '../../widgets/common/kubus_problem_line.dart';
import '../../widgets/creator/flat/collection_page.dart';
import '../../widgets/creator/flat/collection_works.dart';
import '../../widgets/creator/flat/creator_fields.dart';
import '../../widgets/creator/flat/unsaved_guard.dart';
import '../../widgets/inline_loading.dart';
import '../../widgets/navigation/kubus_island.dart';
import '../../widgets/navigation/kubus_page.dart';
import '../../widgets/navigation/kubus_place.dart';
import '../desktop/desktop_shell.dart';

/// Changing a collection, on the same page as making one. Works are added and
/// removed as they are tapped; name, about, visibility and cover are saved.
class CollectionSettingsScreen extends StatefulWidget
    implements KubusIslandAware {
  final int collectionIndex;
  final String collectionName;
  final String? collectionId;
  final bool embedded;

  const CollectionSettingsScreen({
    super.key,
    required this.collectionIndex,
    required this.collectionName,
    this.collectionId,
    this.embedded = false,
  });

  @override
  State<CollectionSettingsScreen> createState() =>
      _CollectionSettingsScreenState();
}

class _CollectionSettingsScreenState extends State<CollectionSettingsScreen> {
  final _nameController = TextEditingController();
  final _descriptionController = TextEditingController();
  final _searchController = TextEditingController();
  final _nameKey = GlobalKey();
  bool _isPublic = true;
  bool _saving = false;
  bool _updatingCover = false;
  Uint8List? _pickedCoverBytes;
  String? _pickedCoverFileName;
  String? _hydratedCollectionId;
  final Set<String> _deleteDialogOpenCollectionIds = <String>{};
  final Set<String> _deleteInFlightCollectionIds = <String>{};

  // What the fields held when they were last read from the collection.
  String _savedName = '';
  String _savedAbout = '';
  bool _savedPublic = true;
  String? _nameProblem;

  /// Set just before the page closes itself, so that nothing is asked.
  bool _leaving = false;
  bool _deleted = false;

  // --- The works ---
  String? _libraryKey;
  bool _libraryLoading = false;
  bool _libraryFailed = false;
  String? _insideReadFor;
  bool _insideReading = false;
  bool _insideFailed = false;

  /// What the person has asked for, ahead of what the record says.
  final Map<String, bool> _asked = <String, bool>{};
  final Set<String> _busyIds = <String>{};

  @override
  void dispose() {
    _nameController.dispose();
    _descriptionController.dispose();
    _searchController.dispose();
    super.dispose();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final collection =
        _resolvedCollection(Provider.of<CollectionsProvider>(context));
    final wallet =
        Provider.of<WalletProvider>(context).currentWalletAddress ?? '';
    final profile = Provider.of<ProfileProvider>(context);
    if (collection == null) return;

    if (collection.id != _hydratedCollectionId) {
      _hydratedCollectionId = collection.id;
      _nameController.text = collection.name;
      _descriptionController.text = collection.description ?? '';
      _isPublic = collection.isPublic;
      _pickedCoverBytes = null;
      _pickedCoverFileName = null;
      _asked.clear();
      _keepSaved();
    }

    // A list record can count works it does not carry.
    if (_insideReadFor != collection.id &&
        collection.artworks.length < collection.artworkCount) {
      _insideReadFor = collection.id;
      _insideReading = true;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) unawaited(_readInside(collection.id));
      });
    }

    final libraryKey = profile.isCurrentAccount(collection.walletAddress) &&
            wallet.trim().isNotEmpty
        ? '${collection.id}:${WalletUtils.canonical(wallet)}'
        : null;
    if (libraryKey == _libraryKey) return;
    _libraryKey = libraryKey;
    _searchController.clear();
    _libraryFailed = false;
    _libraryLoading = libraryKey != null;
    if (libraryKey == null) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) unawaited(_loadLibrary(wallet));
    });
  }

  void _keepSaved() {
    _savedName = _nameController.text;
    _savedAbout = _descriptionController.text;
    _savedPublic = _isPublic;
  }

  Future<void> _readInside(String id) async {
    setState(() {
      _insideReading = true;
      _insideFailed = false;
    });
    var failed = false;
    try {
      await context
          .read<CollectionsProvider>()
          .fetchCollection(id, force: true);
    } catch (_) {
      failed = true;
    }
    if (!mounted) return;
    setState(() {
      _insideReading = false;
      _insideFailed = failed;
    });
  }

  Future<void> _loadLibrary(String walletAddress) async {
    final key = _libraryKey;
    final artworkProvider = context.read<ArtworkProvider>();
    setState(() {
      _libraryLoading = true;
      _libraryFailed = false;
    });
    var failed = false;
    try {
      await artworkProvider.loadArtworksForWallet(walletAddress, force: true);
      failed = artworkProvider.walletArtworksReadFailed(walletAddress);
    } catch (_) {
      failed = true;
    }
    if (!mounted || key != _libraryKey) return;
    setState(() {
      _libraryLoading = false;
      _libraryFailed = failed;
    });
  }

  CollectionRecord? _resolvedCollection(CollectionsProvider provider) {
    final targetId = (widget.collectionId ?? '').trim();
    if (targetId.isNotEmpty) {
      final byId = provider.getCollectionById(targetId);
      if (byId != null) return byId;
    }

    final index = widget.collectionIndex;
    if (index >= 0 && index < provider.collections.length) {
      return provider.collections[index];
    }

    final byName = provider.collections
        .where((item) => item.name.trim() == widget.collectionName.trim());
    if (byName.isNotEmpty) {
      return byName.first;
    }

    return targetId.isNotEmpty ? provider.getCollectionById(targetId) : null;
  }

  Future<void> _pickCover() async {
    if (_updatingCover) return;
    final l10n = AppLocalizations.of(context)!;
    final picked = await FilePicker.platform.pickFiles(
      type: FileType.image,
      withData: true,
    );
    // Closing the picker is a change of mind, not a failure.
    if (picked == null || !mounted) return;
    final file = picked.files.single;
    final bytes = file.bytes;
    if (bytes == null || bytes.isEmpty) {
      ScaffoldMessenger.of(context).showKubusSnackBar(
        SnackBar(content: Text(l10n.commonActionFailedToast)),
      );
      return;
    }

    setState(() {
      _pickedCoverBytes = bytes;
      _pickedCoverFileName = file.name.trim();
    });
  }

  Future<void> _save(CollectionRecord collection) async {
    if (_saving) return;
    final l10n = AppLocalizations.of(context)!;
    final messenger = ScaffoldMessenger.of(context);

    final nameProblem = _nameController.text.trim().isEmpty
        ? l10n.collectionCreatorNameRequiredError
        : null;
    setState(() => _nameProblem = nameProblem);
    if (nameProblem != null) {
      final target = _nameKey.currentContext;
      if (target != null) {
        unawaited(Scrollable.ensureVisible(target, alignment: 0.2));
      }
      return;
    }

    setState(() => _saving = true);
    final provider = context.read<CollectionsProvider>();
    final mutationEpoch = provider.accountEpoch;

    try {
      String? thumbnailUrl;
      if (_pickedCoverBytes != null) {
        setState(() => _updatingCover = true);
        thumbnailUrl = await provider.uploadCollectionThumbnail(
          bytes: _pickedCoverBytes!,
          fileName: (_pickedCoverFileName ?? 'cover.jpg').trim().isEmpty
              ? 'cover.jpg'
              : _pickedCoverFileName!.trim(),
        );
        if (!mounted) return;
        if (mutationEpoch != provider.accountEpoch) return;
        if (thumbnailUrl == null || thumbnailUrl.trim().isEmpty) {
          messenger.showKubusSnackBar(
            SnackBar(content: Text(l10n.commonActionFailedToast)),
          );
          return;
        }
      }

      final updated = await provider.updateCollection(
        id: collection.id,
        name: _nameController.text.trim(),
        description: _descriptionController.text.trim(),
        isPublic: _isPublic,
        thumbnailUrl: thumbnailUrl,
      );
      if (!mounted ||
          mutationEpoch != provider.accountEpoch ||
          updated == null) {
        return;
      }

      messenger.showKubusSnackBar(
        SnackBar(
          content: Text(
            l10n.collectionSettingsSavedToast(_nameController.text.trim()),
          ),
        ),
      );
      setState(() {
        _pickedCoverBytes = null;
        _pickedCoverFileName = null;
        _keepSaved();
      });
      await _close();
    } catch (_) {
      if (!mounted || mutationEpoch != provider.accountEpoch) return;
      messenger.showKubusSnackBar(
        SnackBar(content: Text(l10n.collectionSettingsSaveFailedToast)),
      );
    } finally {
      if (mounted) {
        setState(() {
          _saving = false;
          _updatingCover = false;
        });
      }
    }
  }

  Future<void> _delete(CollectionRecord collection) async {
    if (_deleteDialogOpenCollectionIds.contains(collection.id) ||
        _deleteInFlightCollectionIds.contains(collection.id)) {
      return;
    }

    final l10n = AppLocalizations.of(context)!;
    final collectionsProvider = context.read<CollectionsProvider>();
    _deleteDialogOpenCollectionIds.add(collection.id);
    final confirmed = await showKubusDialog<bool>(
      context: context,
      builder: (dialogContext) => KubusAlertDialog(
        size: KubusDialogSize.compact,
        title: Text(l10n.collectionSettingsDeleteDialogTitle),
        content: KubusFamilyBrandText(
          l10n.collectionSettingsDeleteDialogContent(collection.name),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: Text(l10n.commonCancel),
          ),
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            style: TextButton.styleFrom(
                foregroundColor: KubusColorRoles.of(context).destructive),
            child: Text(l10n.commonDelete),
          ),
        ],
      ),
    ).whenComplete(() {
      _deleteDialogOpenCollectionIds.remove(collection.id);
    });
    if (confirmed != true || !mounted) return;
    if (_deleteInFlightCollectionIds.contains(collection.id)) return;

    _deleteInFlightCollectionIds.add(collection.id);
    final messenger = ScaffoldMessenger.of(context);
    try {
      // Set first: the record goes while the call is still running.
      setState(() => _deleted = true);
      await collectionsProvider.deleteCollection(collection.id);
      if (!mounted) return;
      messenger.showKubusSnackBar(
        SnackBar(content: Text(l10n.collectionSettingsDeletedToast)),
      );
      await _close();
    } catch (_) {
      if (!mounted) return;
      setState(() => _deleted = false);
      messenger.showKubusSnackBar(
        SnackBar(content: Text(l10n.commonActionFailedToast)),
      );
    } finally {
      _deleteInFlightCollectionIds.remove(collection.id);
    }
  }

  List<Artwork> _filterOwnedArtworks(List<Artwork> artworks, String wallet) {
    final normalizedWallet = WalletUtils.canonical(wallet);
    if (normalizedWallet.isEmpty) return const <Artwork>[];

    return artworks.where((artwork) {
      final meta = artwork.metadata ?? const <String, dynamic>{};
      final candidates = <String?>[
        meta['walletAddress']?.toString(),
        meta['wallet_address']?.toString(),
        meta['wallet']?.toString(),
        meta['ownerWallet']?.toString(),
        meta['creatorWallet']?.toString(),
        meta['createdBy']?.toString(),
        meta['created_by']?.toString(),
        artwork.discoveryUserId,
      ];

      for (final candidate in candidates) {
        if (candidate == null) continue;
        if (WalletUtils.equals(candidate, normalizedWallet)) {
          return true;
        }
      }
      final resolved = WalletUtils.resolveFromMap(meta);
      return WalletUtils.equals(resolved, normalizedWallet);
    }).toList();
  }

  /// Leaves once the guard has seen that nothing would be lost.
  Future<void> _close() async {
    setState(() => _leaving = true);
    await WidgetsBinding.instance.endOfFrame;
    if (!mounted) return;
    popDesktopShellAware(context);
  }

  /// Adds or removes one work at once, with the calls the page always made.
  Future<void> _toggle(
    CollectionRecord collection,
    String artworkId,
    bool add,
  ) async {
    if (_busyIds.contains(artworkId)) return;
    final l10n = AppLocalizations.of(context)!;
    final messenger = ScaffoldMessenger.of(context);
    final provider = context.read<CollectionsProvider>();
    final mutationEpoch = provider.accountEpoch;
    setState(() {
      _asked[artworkId] = add;
      _busyIds.add(artworkId);
    });
    try {
      if (add) {
        await provider.addArtworks(
          collectionId: collection.id,
          artworkIds: <String>[artworkId],
        );
      } else {
        await provider.removeArtwork(
          collectionId: collection.id,
          artworkId: artworkId,
        );
      }
      if (!mounted || mutationEpoch != provider.accountEpoch) return;
    } catch (_) {
      if (!mounted || mutationEpoch != provider.accountEpoch) return;
      setState(() => _asked.remove(artworkId));
      messenger.showKubusSnackBar(
        SnackBar(
          content: Text(
            add
                ? l10n.collectionDetailAddArtworkFailedToast
                : l10n.collectionDetailRemoveArtworkFailedToast,
          ),
        ),
      );
    } finally {
      if (mounted) {
        setState(() {
          _busyIds.remove(artworkId);
          if (mutationEpoch != provider.accountEpoch) {
            _asked.remove(artworkId);
          }
        });
      }
    }
  }

  void _open(CollectionRecord collection) {
    unawaited(
      CreatorShellNavigation.openCollectionDetailWorkspace(
        context,
        collectionId: collection.id,
        collectionName: collection.name,
      ),
    );
  }

  void _share(CollectionRecord collection) {
    ShareService().showShareSheet(
      context,
      target: ShareTarget.collection(
        collectionId: collection.id,
        title: collection.name,
      ),
      sourceScreen: 'collection_settings',
    );
  }

  /// The page when there is no collection to show yet, or none at all.
  Widget _bare(Widget child) => KubusPage(
        title: AppLocalizations.of(context)!.commonCollection,
        place: KubusPlace.profile,
        slivers: [SliverToBoxAdapter(child: child)],
      );

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;

    return Consumer<CollectionsProvider>(
      builder: (context, provider, _) {
        if (_deleted || provider.listLoading && provider.collections.isEmpty) {
          return _bare(const Align(
            alignment: Alignment.centerLeft,
            child: InlineLoading(width: 55, height: 34, tileSize: 8),
          ));
        }

        final collection = _resolvedCollection(provider);
        if (collection == null) {
          final id = (widget.collectionId ?? '').trim();
          return _bare(KubusProblemLine(
            l10n.commonDidNotLoad,
            retryLabel: l10n.commonRetry,
            onRetry: id.isEmpty ? null : () => unawaited(_readInside(id)),
          ));
        }
        return _page(context, collection);
      },
    );
  }

  Widget _page(BuildContext context, CollectionRecord collection) {
    final l10n = AppLocalizations.of(context)!;
    final canEdit = context
        .watch<ProfileProvider>()
        .isCurrentAccount(collection.walletAddress);
    final wallet =
        context.watch<WalletProvider>().currentWalletAddress?.trim() ?? '';
    final owned = _libraryKey == null
        ? const <Artwork>[]
        : _filterOwnedArtworks(
            context.watch<ArtworkProvider>().artworks,
            wallet,
          );

    final inside = <String>{for (final work in collection.artworks) work.id};
    final works = <CollectionWork>[
      for (final work in collection.artworks)
        CollectionWork(
          id: work.id,
          title: work.title.isEmpty ? l10n.commonUntitled : work.title,
          artist: isRecordedArtistName(work.artistName)
              ? work.artistName!.trim()
              : null,
          imageUrl: MediaUrlResolver.resolveDisplayUrl(work.imageUrl),
          about: work.description ?? '',
        ),
      for (final artwork in owned)
        if (!inside.contains(artwork.id))
          CollectionWork(
            id: artwork.id,
            title: artwork.title,
            artist: artwork.recordedArtist,
            imageUrl: MediaUrlResolver.resolveDisplayUrl(artwork.imageUrl),
            cacheVersion: KubusCachedImage.versionTokenFromDate(
              artwork.mediaVersionDate,
            ),
            about: artwork.description,
          ),
    ];
    final chosen = <String>{
      for (final work in works)
        if (_asked[work.id] ?? inside.contains(work.id)) work.id,
    };

    final needsWallet = canEdit && wallet.isEmpty;
    final loading = _libraryLoading || _insideReading;
    final failed = !loading && (_libraryFailed || _insideFailed);
    final collab = canEdit && AppConfig.isFeatureEnabled('collabInvites');

    return ListenableBuilder(
      listenable: Listenable.merge([_nameController, _descriptionController]),
      builder: (context, _) => CreatorUnsavedGuard(
        dirty: canEdit &&
            !_leaving &&
            (_nameController.text != _savedName ||
                _descriptionController.text != _savedAbout ||
                _isPublic != _savedPublic ||
                _pickedCoverBytes != null),
        busy: _saving && !_leaving,
        child: CollectionPage(
          cover: CollectionCover(
            recordId: collection.id,
            bytes: _pickedCoverBytes,
            url: MediaUrlResolver.resolveDisplayUrl(collection.thumbnailUrl),
            onPick: canEdit && !_saving ? _pickCover : null,
            onRemove: canEdit && !_saving && _pickedCoverBytes != null
                ? () => setState(() {
                      _pickedCoverBytes = null;
                      _pickedCoverFileName = null;
                    })
                : null,
          ),
          nameController: _nameController,
          aboutController: _descriptionController,
          nameKey: _nameKey,
          nameProblem:
              _nameController.text.trim().isEmpty ? _nameProblem : null,
          enabled: canEdit && !_saving,
          isPublic: _isPublic,
          onPublicChanged: (value) => setState(() => _isPublic = value),
          works: CollectionWorksData(
            works: works,
            chosen: chosen,
            busy: _busyIds,
            search: _searchController,
            loading: loading,
            failed: failed,
            onRetry: () {
              if (_insideFailed) unawaited(_readInside(collection.id));
              if (_libraryFailed) unawaited(_loadLibrary(wallet));
            },
            unavailable: needsWallet ? l10n.collectionWorksConnectWallet : null,
            unavailableAction: l10n.exploreOnlyConnectWalletAction,
            onUnavailableAction:
                needsWallet && Web3EntryGate.canOpenRoute('/connect-wallet')
                    ? () => Navigator.of(context).pushNamed('/connect-wallet')
                    : null,
            note: canEdit ? l10n.collectionWorksAtOnce : null,
            onToggle: canEdit
                ? (id) => unawaited(
                      _toggle(collection, id, !chosen.contains(id)),
                    )
                : null,
            onMakeOne: canEdit
                ? () => unawaited(
                      CreatorShellNavigation.openArtworkCreatorWorkspace(
                        context,
                        overShell: true,
                      ),
                    )
                : null,
          ),
          action: CollectionActions(
            action: canEdit
                ? CreatorButton(
                    key: const Key('collection_save'),
                    label: l10n.collectionSaveChanges,
                    busy: _saving,
                    minWidth: 204,
                    onPressed: () => unawaited(_save(collection)),
                  )
                : null,
            links: [
              CreatorLink(
                key: const Key('collection_open'),
                label: l10n.collectionCreatorQuickActionOpen,
                onPressed: () => _open(collection),
              ),
              CreatorLink(
                key: const Key('collection_share'),
                label: l10n.commonShare,
                onPressed: () => _share(collection),
              ),
            ],
          ),
          foot: [
            if (collab) ...[
              const SizedBox(height: KubusSpace.s55),
              Text(
                l10n.collectionSettingsCollaboration,
                style: KubusFamilyType.of(context).subheading,
              ),
              CollaborationPanel(
                entityType: 'collection',
                entityId: collection.id,
                embedded: true,
              ),
            ],
            if (canEdit) ...[
              const SizedBox(height: KubusSpace.s55),
              Align(
                alignment: AlignmentDirectional.centerStart,
                child: TextButton.icon(
                  key: const Key('collection_delete'),
                  onPressed: () => unawaited(_delete(collection)),
                  style: TextButton.styleFrom(
                    foregroundColor: KubusColorRoles.of(context).destructive,
                    minimumSize: const Size(44, 44),
                    padding: EdgeInsets.zero,
                    textStyle: KubusFamilyType.of(context).link.copyWith(
                          decoration: TextDecoration.underline,
                        ),
                  ),
                  icon: KubusIcon(
                    KubusGlyph.trash,
                    size: 20,
                    color: KubusColorRoles.of(context).destructive,
                  ),
                  label: Text(l10n.collectionSettingsDeleteButton),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
