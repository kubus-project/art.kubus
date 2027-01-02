import 'dart:async';
import 'dart:typed_data';

import 'package:art_kubus/l10n/app_localizations.dart';
import 'package:art_kubus/widgets/kubus_snackbar.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../models/artwork.dart';
import '../../../providers/artwork_provider.dart';
import '../../../providers/collections_provider.dart';
import '../../../providers/profile_provider.dart';
import '../../../providers/web3provider.dart';
import '../../../services/account_identity.dart';
import '../../../utils/artwork_author_key.dart';
import '../../../utils/artwork_authorship.dart';
import '../../../utils/creator_shell_navigation.dart';
import '../../../utils/kubus_family_tokens.dart';
import '../../../utils/media_url_resolver.dart';
import '../../../utils/wallet_utils.dart';
import '../../../widgets/common/kubus_cached_image.dart';
import '../../../widgets/creator/creator_kit.dart'
    show CreatorDescriptionTextField;
import '../../../widgets/creator/flat/collection_page.dart';
import '../../../widgets/creator/flat/collection_works.dart';
import '../../../widgets/creator/flat/creator_fields.dart';
import '../../../widgets/creator/flat/unsaved_guard.dart';
import '../../../widgets/disk_cached_artwork_image.dart';
import '../../../widgets/navigation/kubus_island.dart';
import '../../art/collection_settings_screen.dart';
import '../../../widgets/common/kubus_problem_line.dart';

/// Making a collection. After the first save on desktop the same page goes on
/// as the collection's own, so a second save changes it.
class CollectionCreator extends StatefulWidget implements KubusIslandAware {
  final void Function(String collectionId)? onCreated;

  /// When `true` the desktop shell hosts the creator.
  final bool embedded;

  const CollectionCreator({
    super.key,
    this.onCreated,
    this.embedded = false,
  });

  @override
  State<CollectionCreator> createState() => _CollectionCreatorState();
}

class _CollectionCreatorState extends State<CollectionCreator> {
  final _nameController = TextEditingController();
  final _descriptionController = TextEditingController();
  final _searchController = TextEditingController();
  final _nameKey = GlobalKey();
  bool _isPublic = true;
  bool _isSubmitting = false;

  /// Set just before the page closes itself, so that nothing is asked.
  bool _leaving = false;
  String? _nameProblem;
  String? _aboutProblem;

  Uint8List? _coverBytes;
  String? _coverFileName;

  // --- Artwork selection state ---
  final Set<String> _selectedArtworkIds = <String>{};
  bool _artworksLoading = false;
  String? _authorScopeKey;
  int _authorLoadGeneration = 0;
  String _lastPrefetchedArtworkSignature = '';
  String? _createdCollectionId;
  bool _partialSuccessWithoutId = false;

  @override
  void dispose() {
    _authorLoadGeneration++;
    _nameController.dispose();
    _descriptionController.dispose();
    _searchController.dispose();
    super.dispose();
  }

  Future<void> _loadArtworksForAuthor(ArtworkAuthorKey authorKey) async {
    final loadGeneration = ++_authorLoadGeneration;
    final scopeKey = authorKey.cacheKey;
    final artworkProvider = context.read<ArtworkProvider>();
    setState(() => _artworksLoading = true);
    try {
      await artworkProvider.loadArtworksForAuthor(authorKey);
      if (!mounted ||
          loadGeneration != _authorLoadGeneration ||
          scopeKey != _authorScopeKey) {
        return;
      }
      final loaded = artworkProvider.artworksForAuthor(authorKey);
      _prefetchArtworkImages(loaded);
    } catch (_) {
      // The provider keeps the failure; the page says it.
    } finally {
      if (mounted &&
          loadGeneration == _authorLoadGeneration &&
          scopeKey == _authorScopeKey) {
        setState(() => _artworksLoading = false);
      }
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final profile = context.read<ProfileProvider>().currentUser;
    final web3 = context.read<Web3Provider>();
    final authorKey = ArtworkAuthorKey.resolve(
      walletAddress: WalletUtils.coalesce(
        walletAddress: profile?.walletAddress,
        wallet: web3.walletAddress,
      ),
      accountId: profile?.accountId,
      profileId: profile?.id,
    );
    final nextScopeKey = authorKey?.cacheKey;
    if (_authorScopeKey == nextScopeKey) return;
    if (_authorScopeKey != null) {
      _authorLoadGeneration++;
      _selectedArtworkIds.clear();
      _searchController.clear();
      _artworksLoading = false;
      _lastPrefetchedArtworkSignature = '';
    }
    _authorScopeKey = nextScopeKey;
    if (authorKey == null) return;
    // The library opens with the page.
    _artworksLoading = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || _authorScopeKey != nextScopeKey) return;
      unawaited(_loadArtworksForAuthor(authorKey));
    });
  }

  void _prefetchArtworkImages(List<Artwork> artworks) {
    if (artworks.isEmpty) return;
    final signature = artworks
        .take(8)
        .map((artwork) => (artwork.imageUrl ?? '').trim())
        .where((url) => url.isNotEmpty)
        .join('|');
    if (signature.isEmpty || signature == _lastPrefetchedArtworkSignature) {
      return;
    }
    _lastPrefetchedArtworkSignature = signature;

    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      for (final artwork in artworks.take(8)) {
        final url = (artwork.imageUrl ?? '').trim();
        if (url.isEmpty) continue;
        unawaited(prefetchDiskCachedArtworkImage(url));
      }
    });
  }

  Future<void> _pickCoverImage() async {
    final l10n = AppLocalizations.of(context)!;
    final messenger = ScaffoldMessenger.of(context);
    final failedToast = l10n.commonActionFailedToast;
    final picked = await FilePicker.platform.pickFiles(
      type: FileType.image,
      withData: true,
    );
    // Closing the picker is a change of mind, not a failure.
    if (picked == null || !mounted) return;
    final file = picked.files.single;
    final bytes = file.bytes;
    if (bytes == null || bytes.isEmpty) {
      messenger.showKubusSnackBar(
        SnackBar(content: Text(failedToast)),
      );
      return;
    }
    setState(() {
      _coverBytes = bytes;
      _coverFileName = file.name.trim();
    });
  }

  Future<void> _submit() async {
    if (_isSubmitting) return;
    final l10n = AppLocalizations.of(context)!;
    final messenger = ScaffoldMessenger.of(context);
    final collectionsProvider = context.read<CollectionsProvider>();
    final profileProvider = context.read<ProfileProvider>();
    final web3Provider = context.read<Web3Provider>();

    final nameProblem = _nameController.text.trim().isEmpty
        ? l10n.collectionCreatorNameRequiredError
        : null;
    final aboutProblem = _descriptionController.text.length >
            CreatorDescriptionTextField.maxDescriptionLength
        ? l10n.creatorDescriptionTooLongError
        : null;
    setState(() {
      _nameProblem = nameProblem;
      _aboutProblem = aboutProblem;
    });
    if (nameProblem != null) {
      final target = _nameKey.currentContext;
      if (target != null) {
        unawaited(Scrollable.ensureVisible(target, alignment: 0.2));
      }
    }
    if (nameProblem != null || aboutProblem != null) return;

    final accountEpoch = AccountIdentity.accountEpoch;
    setState(() => _isSubmitting = true);

    try {
      String? thumbnailUrl;
      if (_coverBytes != null) {
        if (AccountIdentity.accountEpoch != accountEpoch) return;
        final safeName = (_coverFileName ?? 'cover.jpg').trim();
        thumbnailUrl = await collectionsProvider.uploadCollectionThumbnail(
          bytes: _coverBytes!,
          fileName: safeName.isEmpty ? 'cover.jpg' : safeName,
        );
        if (AccountIdentity.accountEpoch != accountEpoch) return;
        if (!mounted) return;
        if (thumbnailUrl == null || thumbnailUrl.isEmpty) {
          messenger.showKubusSnackBar(
            SnackBar(content: Text(l10n.commonActionFailedToast)),
          );
          return;
        }
      }

      // Create collection through provider with false-failure fallback handling
      final createStartedAt = DateTime.now().toUtc();
      if (AccountIdentity.accountEpoch != accountEpoch) return;
      final createResult = await collectionsProvider.createCollection(
        name: _nameController.text.trim(),
        description: _descriptionController.text.trim().isEmpty
            ? null
            : _descriptionController.text.trim(),
        isPublic: _isPublic,
        thumbnailUrl: thumbnailUrl,
        walletAddress: WalletUtils.coalesce(
          walletAddress: profileProvider.currentUser?.walletAddress,
          wallet: web3Provider.walletAddress,
        ),
      );
      if (AccountIdentity.accountEpoch != accountEpoch) return;

      if (!mounted) return;

      if (!createResult.success) {
        messenger.showKubusSnackBar(
          SnackBar(content: Text(l10n.collectionCreatorCreateFailed)),
        );
        return;
      }

      var collectionId = createResult.collectionId;
      if (collectionId == null) {
        final walletAddress = WalletUtils.coalesce(
          walletAddress: profileProvider.currentUser?.walletAddress,
          wallet: web3Provider.walletAddress,
        );
        if (createResult.refreshRequired) {
          if (AccountIdentity.accountEpoch != accountEpoch) return;
          await collectionsProvider.loadCollections(
            refresh: true,
            walletAddress: walletAddress,
          );
          if (AccountIdentity.accountEpoch != accountEpoch) return;
          if (!mounted) return;
        }
        final likelyCollection =
            collectionsProvider.findLikelyCollectionByNameAndWallet(
          name: _nameController.text.trim(),
          walletAddress: walletAddress,
          createdAfter: createStartedAt.subtract(const Duration(seconds: 5)),
        );
        collectionId = likelyCollection?.id;
      }

      if (collectionId == null) {
        setState(() {
          _createdCollectionId = null;
          _partialSuccessWithoutId = true;
        });
        messenger.showKubusSnackBar(
          SnackBar(content: Text(l10n.collectionCreatorPartialSuccessToast)),
          tone: KubusSnackBarTone.warning,
        );
        return;
      }

      // Add selected artworks to the newly created collection.
      bool artworkAttachmentFailed = false;
      if (_selectedArtworkIds.isNotEmpty) {
        try {
          if (AccountIdentity.accountEpoch != accountEpoch) return;
          await collectionsProvider.addArtworks(
            collectionId: collectionId,
            artworkIds: _selectedArtworkIds.toList(),
          );
          if (AccountIdentity.accountEpoch != accountEpoch) return;
        } catch (_) {
          if (AccountIdentity.accountEpoch != accountEpoch) return;
          // Non-fatal: collection was created, artworks may fail to attach.
          artworkAttachmentFailed = true;
        }
      }

      if (!mounted) return;

      // Show appropriate success message
      String successMessage = l10n.commonSavedToast;
      if (artworkAttachmentFailed) {
        // Partial success: collection created but artworks failed
        successMessage =
            l10n.collectionCreatorPartialSuccessArtworkAttachmentFailedToast;
      } else if (createResult.refreshRequired) {
        // Collection created but needed refresh to resolve ID
        successMessage = l10n.commonSavedToast;
      }

      if (widget.embedded) {
        setState(() {
          _createdCollectionId = collectionId;
          _partialSuccessWithoutId = false;
        });
        messenger.showKubusSnackBar(
          SnackBar(content: Text(successMessage)),
          tone: artworkAttachmentFailed ? KubusSnackBarTone.warning : null,
        );
        return;
      }

      if (artworkAttachmentFailed) {
        messenger.showKubusSnackBar(
          SnackBar(content: Text(successMessage)),
          tone: KubusSnackBarTone.warning,
        );
      }

      // Everything is stored: let the guard stand down before the page goes.
      setState(() => _leaving = true);
      await WidgetsBinding.instance.endOfFrame;
      if (!mounted) return;

      widget.onCreated?.call(collectionId);

      if (widget.onCreated == null) {
        Navigator.of(context).pop(collectionId);
      }
    } catch (e) {
      if (AccountIdentity.accountEpoch != accountEpoch) return;
      if (!mounted) return;
      ScaffoldMessenger.of(context).showKubusSnackBar(
        SnackBar(content: Text(l10n.collectionCreatorCreateFailedWithError)),
      );
    } finally {
      if (mounted) {
        setState(() => _isSubmitting = false);
      }
    }
  }

  List<CollectionWork> _works(List<Artwork> artworks) => [
        for (final artwork in artworks)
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

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final createdId = _createdCollectionId;
    if (createdId != null) {
      return CollectionSettingsScreen(
        collectionIndex: -1,
        collectionName: _nameController.text.trim(),
        collectionId: createdId,
      );
    }

    final profileProvider = context.watch<ProfileProvider>();
    final web3Provider = context.watch<Web3Provider>();
    final walletAddress = WalletUtils.coalesce(
      walletAddress: profileProvider.currentUser?.walletAddress,
      wallet: web3Provider.walletAddress,
    );
    // Wallet when the account has one; otherwise the account id.
    final authorKey = ArtworkAuthorKey.resolve(
      walletAddress: walletAddress,
      accountId: profileProvider.currentUser?.accountId,
      profileId: profileProvider.currentUser?.id,
    );
    final artworkProvider = context.watch<ArtworkProvider>();
    final artworks = authorKey == null
        ? const <Artwork>[]
        : artworkProvider.artworksForAuthor(authorKey);
    if (artworks.isNotEmpty) _prefetchArtworkImages(artworks);
    final failed = authorKey != null &&
        (authorKey.isWallet
            ? artworkProvider.walletArtworksReadFailed(authorKey.wallet)
            : artworkProvider.authorListErrorFor(authorKey) != null);

    return ListenableBuilder(
      listenable: Listenable.merge([_nameController, _descriptionController]),
      builder: (context, _) => CreatorUnsavedGuard(
        dirty: !_leaving &&
            (_nameController.text.isNotEmpty ||
                _descriptionController.text.isNotEmpty ||
                _coverBytes != null ||
                _selectedArtworkIds.isNotEmpty ||
                !_isPublic),
        busy: _isSubmitting && !_leaving,
        child: CollectionPage(
          lede: l10n.collectionCreatorLede,
          cover: CollectionCover(
            recordId: 'new-collection',
            bytes: _coverBytes,
            onPick: _isSubmitting ? null : _pickCoverImage,
            onRemove: _coverBytes == null || _isSubmitting
                ? null
                : () => setState(() {
                      _coverBytes = null;
                      _coverFileName = null;
                    }),
          ),
          nameController: _nameController,
          aboutController: _descriptionController,
          nameKey: _nameKey,
          nameProblem:
              _nameController.text.trim().isEmpty ? _nameProblem : null,
          aboutProblem: _aboutProblem,
          enabled: !_isSubmitting,
          isPublic: _isPublic,
          onPublicChanged: (value) => setState(() => _isPublic = value),
          works: CollectionWorksData(
            works: _works(artworks),
            chosen: _selectedArtworkIds,
            search: _searchController,
            loading: _artworksLoading && artworks.isEmpty,
            failed: failed && !_artworksLoading,
            onRetry: authorKey == null
                ? null
                : () => unawaited(_loadArtworksForAuthor(authorKey)),
            unavailable: authorKey == null ? l10n.collectionWorksSignIn : null,
            unavailableAction: l10n.commonSignIn,
            onUnavailableAction: authorKey == null
                ? () => Navigator.of(context).pushNamed('/sign-in')
                : null,
            onToggle: _isSubmitting
                ? null
                : (id) => setState(() {
                      if (!_selectedArtworkIds.remove(id)) {
                        _selectedArtworkIds.add(id);
                      }
                    }),
            onMakeOne: () => unawaited(
              CreatorShellNavigation.openArtworkCreatorWorkspace(
                context,
                overShell: true,
              ),
            ),
          ),
          foot: [
            if (_partialSuccessWithoutId) ...[
              KubusProblemLine(
                _selectedArtworkIds.isEmpty
                    ? l10n.collectionCreatorPartialSuccessInfoBox
                    : '${l10n.collectionCreatorPartialSuccessInfoBox} '
                        '${l10n.collectionCreatorPartialSuccessArtworkAttachmentInfo}',
              ),
              const SizedBox(height: KubusSpace.s13),
            ],
            CollectionActions(
              action: CreatorButton(
                key: const Key('collection_save'),
                label: l10n.collectionCreatorQuickActionSave,
                busy: _isSubmitting,
                minWidth: 204,
                onPressed: () => unawaited(_submit()),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
