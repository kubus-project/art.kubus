import 'dart:async';

import 'package:art_kubus/models/artwork.dart';
import 'package:art_kubus/utils/design_tokens.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import 'package:art_kubus/l10n/app_localizations.dart';

import '../../config/config.dart';
import '../../providers/artwork_provider.dart';
import '../../providers/app_refresh_provider.dart';
import '../../providers/collab_provider.dart';
import '../../providers/profile_provider.dart';
import '../../services/backend_api_service.dart';
import '../../services/profile_package_mutation_tracker.dart';
import '../../services/share/share_service.dart';
import '../../services/share/share_types.dart';
import '../../utils/artwork_authorship.dart';
import '../../utils/artwork_editorial_hold_message.dart';
import '../../utils/authored_by_self.dart';
import '../../utils/artwork_media_resolver.dart';
import '../../utils/artwork_navigation.dart';
import '../../utils/wallet_utils.dart';
import '../../widgets/authored_by_self_toggle.dart';
import '../../widgets/creator/creator_kit.dart';
import '../../widgets/collaboration_panel.dart';
import '../../widgets/common/subject_options_sheet.dart';
import '../../widgets/common/kubus_atmosphere.dart';
import '../../widgets/kubus_button.dart';
import '../../utils/kubus_color_roles.dart';
import '../../utils/media_url_resolver.dart';
import '../../widgets/detail/detail_shell_components.dart';
import '../../widgets/inline_loading.dart';
import '../../widgets/artwork_private_preview_image.dart';
import '../../widgets/glass_components.dart';
import '../../widgets/spatial/spatial_account_rebuild.dart';
import '../desktop/desktop_shell.dart';
import '../spatial/artwork_spatial_upload_screen.dart';
import '../web3/artist/artwork_ar_manager_screen.dart';
import 'package:art_kubus/widgets/kubus_snackbar.dart';
import '../../widgets/navigation/kubus_island.dart';

/// Who owns this editor's screen chrome — the back affordance, the screen
/// title and the top-level actions.
///
/// It is an explicit, typed decision made by the caller, not something inferred
/// from screen width. Inference is what produced the duplicated title and the
/// two back buttons: the desktop shell wrapped the editor in a sub-screen
/// header *and* the editor, seeing a wide window, built its own creator-shell
/// header inside it.
enum ArtworkEditChrome {
  /// A pushed route of its own: the editor owns an [AppBar] with the screen
  /// title, the subject actions and Save.
  standalone,

  /// The desktop creator workspace: the editor owns one
  /// [DesktopCreatorShell] header — back, the artwork's title, the subject
  /// actions — and its own editing sidebar. The caller must **not** wrap it
  /// in another shell header.
  workspace,

  /// Chrome belongs to something else entirely: the editor renders only its
  /// body. For a host that already provides a title and a back affordance.
  bodyOnly,
}

/// Signature of the upload used for a replacement cover or AR model.
typedef EditorUpload = Future<Map<String, dynamic>> Function({
  required List<int> fileBytes,
  required String fileName,
  required String fileType,
  Map<String, String>? metadata,
});

class ArtworkEditScreen extends StatefulWidget {
  final String artworkId;

  /// Which chrome this instance owns. See [ArtworkEditChrome].
  final ArtworkEditChrome chrome;

  /// Uploads a cover or AR model and returns the backend's upload response.
  /// Defaults to [BackendApiService.uploadFile]; tests inject a deterministic
  /// one because the real uploader retries on real timers.
  @visibleForTesting
  final EditorUpload? uploadFile;

  const ArtworkEditScreen({
    super.key,
    required this.artworkId,
    this.chrome = ArtworkEditChrome.standalone,
    this.uploadFile,
  });

  /// True where the editor sits inside a desktop workspace rather than being
  /// a page of its own, so the body drops the controls the workspace shell
  /// and sidebar already provide.
  bool get isEmbedded => chrome != ArtworkEditChrome.standalone;

  @override
  State<ArtworkEditScreen> createState() => _ArtworkEditScreenState();
}

class _ArtworkEditScreenState extends State<ArtworkEditScreen>
    with SpatialAccountRebuild<ArtworkEditScreen> {
  late final TextEditingController _titleController;
  late final TextEditingController _artistController;
  late final TextEditingController _descriptionController;
  late final TextEditingController _categoryController;
  late final TextEditingController _tagsController;
  late final TextEditingController _locationNameController;
  late final TextEditingController _latitudeController;
  late final TextEditingController _longitudeController;
  late final TextEditingController _priceController;
  late final TextEditingController _arScaleController;

  bool _loading = true;
  String? _error;
  bool _seeded = false;

  Uint8List? _nextCoverBytes;
  String? _nextCoverName;
  Uint8List? _nextModelBytes;
  String? _nextModelName;

  bool _isSaving = false;
  bool _arEnabled = false;
  (String, String)? _spatialUploadCheck;
  bool _canSpatialUpload = false;

  /// "I am the creator": the box as the form opened (from the artwork's
  /// attributed author) and as it stands now.
  bool _initialAuthoredBySelf = false;
  bool _authoredBySelf = false;

  /// The artist field as the form opened. The artwork's credit is written only
  /// when the field differs from this, i.e. after an explicit edit or toggle,
  /// never because the form was seeded.
  String _seededArtistText = '';
  final Set<String> _deleteDialogOpenArtworkIds = <String>{};
  final Set<String> _deleteInFlightArtworkIds = <String>{};

  void _checkSpatialUploadAccess(bool signedIn) {
    final api = BackendApiService();
    final check = kIsWeb &&
            widget.artworkId == ArtworkSpatialUploadScreen.pilotArtworkId &&
            signedIn &&
            !api.hasPendingAccountSwitch
        ? (widget.artworkId, api.authAccountKey)
        : null;
    if (_spatialUploadCheck == check) return;
    _spatialUploadCheck = check;
    _canSpatialUpload = false;
    if (check == null) return;
    unawaited(_loadSpatialUploadAccess(api, check));
  }

  Future<void> _loadSpatialUploadAccess(
    BackendApiService api,
    (String, String) check,
  ) async {
    try {
      await api.getSpatialUploadDraft(check.$1);
    } on Exception {
      return;
    }
    if (!mounted || _spatialUploadCheck != check) return;
    if (!api.isSessionOfAccount(check.$2)) {
      _spatialUploadCheck = null;
      return;
    }
    setState(() => _canSpatialUpload = true);
  }

  @override
  void onAccountIdentityChanged() {
    _checkSpatialUploadAccess(
      context.read<ProfileProvider>().isSignedIn,
    );
  }

  @override
  void didUpdateWidget(covariant ArtworkEditScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.artworkId != widget.artworkId) {
      _checkSpatialUploadAccess(
        context.read<ProfileProvider>().isSignedIn,
      );
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _checkSpatialUploadAccess(context.watch<ProfileProvider>().isSignedIn);
  }

  List<SubjectOptionsAction> _buildSubjectActions(Artwork artwork) {
    final l10n = AppLocalizations.of(context)!;
    final myRole = _resolveCurrentCollabRole(artwork);
    final canEdit = _canEditArtwork(myRole);
    final canPublish = _canPublishArtwork(myRole);
    final canDelete = _canDeleteArtwork(myRole);
    return [
      SubjectOptionsAction(
        id: 'open',
        icon: Icons.open_in_new_outlined,
        label: l10n.commonOpen,
        onSelected: () {
          unawaited(openArtwork(context, artwork.id, source: 'artwork_edit'));
        },
      ),
      SubjectOptionsAction(
        id: 'share',
        icon: Icons.share_outlined,
        label: l10n.commonShare,
        onSelected: () {
          ShareService().showShareSheet(
            context,
            target: ShareTarget.artwork(
              artworkId: artwork.id,
              title: artwork.title,
            ),
            sourceScreen: 'artwork_edit',
          );
        },
      ),
      if (canPublish)
        SubjectOptionsAction(
          id: artwork.isPublic ? 'unpublish' : 'publish',
          icon: artwork.isPublic
              ? Icons.visibility_off_outlined
              : Icons.publish_outlined,
          label: artwork.isPublic ? l10n.commonUnpublish : l10n.commonPublish,
          onSelected: () => _togglePublication(artwork),
        ),
      if (AppConfig.enableARViewer)
        SubjectOptionsAction(
          id: 'ar_manager',
          icon: Icons.view_in_ar_outlined,
          label: l10n.commonViewInAr,
          onSelected: () => _openArManager(artwork),
        ),
      if (canEdit && canDelete)
        SubjectOptionsAction(
          id: 'delete',
          icon: Icons.delete_outline,
          label: l10n.commonDelete,
          isDestructive: true,
          onSelected: () => _deleteArtwork(artwork),
        ),
    ];
  }

  int? _roleRank(String? role) {
    switch ((role ?? '').trim().toLowerCase()) {
      case 'owner':
      case 'creator':
      case 'author':
        return 5;
      case 'admin':
        return 4;
      case 'publisher':
        return 3;
      case 'editor':
        return 2;
      case 'curator':
        return 1;
      case 'viewer':
        return 0;
      default:
        return null;
    }
  }

  String? _resolveCurrentCollabRole(Artwork artwork) {
    final profile = context.read<ProfileProvider>();
    final viewerWallet = WalletUtils.canonical(
      profile.currentUser?.walletAddress,
    );
    if (viewerWallet.isNotEmpty &&
        WalletUtils.equals(viewerWallet, artwork.walletAddress)) {
      return 'owner';
    }

    final members = context.read<CollabProvider>().collaboratorsFor(
          'artwork',
          artwork.id,
        );
    for (final member in members) {
      final memberWallet = WalletUtils.canonical(member.user?.walletAddress);
      if (memberWallet.isNotEmpty &&
          WalletUtils.equals(memberWallet, viewerWallet)) {
        return member.role;
      }
      if (WalletUtils.equals(member.userId, viewerWallet)) {
        return member.role;
      }
    }
    return null;
  }

  bool _canEditArtwork(String? role) => (_roleRank(role) ?? -1) >= 2;
  bool _canPublishArtwork(String? role) => (_roleRank(role) ?? -1) >= 3;
  bool _canDeleteArtwork(String? role) => (_roleRank(role) ?? -1) >= 4;

  Future<void> _openArManager(Artwork artwork) async {
    final shellScope = DesktopShellScope.of(context);
    if (shellScope != null && widget.isEmbedded) {
      shellScope.pushScreen(
        DesktopSubScreen(
          title: AppLocalizations.of(context)?.commonViewInAr ?? 'AR',
          child: ArtworkArManagerScreen(artworkId: artwork.id),
        ),
      );
      return;
    }

    await Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => ArtworkArManagerScreen(artworkId: artwork.id),
      ),
    );
  }

  Future<void> _togglePublication(Artwork artwork) async {
    final l10n = AppLocalizations.of(context)!;
    final messenger = ScaffoldMessenger.of(context);
    final provider = context.read<ArtworkProvider>();
    final profileProvider = context.read<ProfileProvider>();
    if (profileProvider.isSignedIn != true) {
      messenger.showKubusSnackBar(
        SnackBar(content: Text(l10n.communityCommentAuthRequiredToast)),
      );
      return;
    }
    if (!_canPublishArtwork(_resolveCurrentCollabRole(artwork))) {
      messenger.showKubusSnackBar(
        SnackBar(content: Text(l10n.commonActionFailedToast)),
      );
      return;
    }
    if (!_canEditArtwork(_resolveCurrentCollabRole(artwork))) {
      messenger.showKubusSnackBar(
        SnackBar(content: Text(l10n.commonActionFailedToast)),
      );
      return;
    }

    try {
      final updated = artwork.isPublic
          ? await provider.unpublishArtwork(artwork.id)
          : await provider.publishArtwork(artwork.id);
      if (!mounted) return;
      messenger.showKubusSnackBar(
        SnackBar(
          content: Text(
            updated != null
                ? l10n.commonSavedToast
                : l10n.commonActionFailedToast,
          ),
        ),
      );
    } on ArtworkEditorialHoldException catch (hold) {
      if (!mounted) return;
      messenger.showKubusSnackBar(
        SnackBar(content: Text(artworkEditorialHoldMessage(l10n, hold))),
      );
    } catch (_) {
      if (!mounted) return;
      messenger.showKubusSnackBar(
        SnackBar(content: Text(l10n.commonActionFailedToast)),
      );
    }
  }

  Future<void> _deleteArtwork(Artwork artwork) async {
    if (_deleteDialogOpenArtworkIds.contains(artwork.id) ||
        _deleteInFlightArtworkIds.contains(artwork.id)) {
      return;
    }

    final l10n = AppLocalizations.of(context)!;
    final scheme = Theme.of(context).colorScheme;
    final artworkProvider = context.read<ArtworkProvider>();
    final messenger = ScaffoldMessenger.of(context);
    final navigator = Navigator.of(context);
    _deleteDialogOpenArtworkIds.add(artwork.id);
    final confirmed = await showKubusDialog<bool>(
      context: context,
      builder: (dialogContext) => KubusAlertDialog(
        size: KubusDialogSize.compact,
        backgroundColor: scheme.surfaceContainerHighest,
        title: Text(l10n.artistGalleryDeleteArtworkTitle),
        content: Text(l10n.artistGalleryDeleteConfirmBody(artwork.title)),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: Text(l10n.commonCancel),
          ),
          ElevatedButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            style: ElevatedButton.styleFrom(
                backgroundColor: KubusColorRoles.of(context).destructive),
            child: Text(l10n.commonDelete),
          ),
        ],
      ),
    ).whenComplete(() {
      _deleteDialogOpenArtworkIds.remove(artwork.id);
    });
    if (confirmed != true) return;
    if (!mounted) return;
    if (_deleteInFlightArtworkIds.contains(artwork.id)) return;
    if (context.read<ProfileProvider>().isSignedIn != true) {
      messenger.showKubusSnackBar(
        SnackBar(content: Text(l10n.communityCommentAuthRequiredToast)),
      );
      return;
    }
    if (!_canDeleteArtwork(_resolveCurrentCollabRole(artwork))) {
      messenger.showKubusSnackBar(
        SnackBar(content: Text(l10n.commonActionFailedToast)),
      );
      return;
    }

    _deleteInFlightArtworkIds.add(artwork.id);
    try {
      final deleted = await BackendApiService().deleteArtwork(artwork.id);
      if (!mounted) return;
      if (!deleted) {
        messenger.showKubusSnackBar(
          SnackBar(content: Text(l10n.commonActionFailedToast)),
        );
        return;
      }
      ProfilePackageMutationTracker.artworkChanged(
        artwork,
        kind: ProfilePackageMutationKind.artworkDeleted,
      );
      artworkProvider.removeArtwork(artwork.id);
      navigator.maybePop();
      messenger.showKubusSnackBar(
        SnackBar(content: Text(l10n.artistGalleryDeletedToast(artwork.title))),
      );
    } catch (_) {
      if (!mounted) return;
      messenger.showKubusSnackBar(
        SnackBar(content: Text(l10n.commonActionFailedToast)),
      );
    } finally {
      _deleteInFlightArtworkIds.remove(artwork.id);
    }
  }

  @override
  void initState() {
    super.initState();
    _titleController = TextEditingController();
    _artistController = TextEditingController();
    _descriptionController = TextEditingController();
    _categoryController = TextEditingController();
    _tagsController = TextEditingController();
    _locationNameController = TextEditingController();
    _latitudeController = TextEditingController();
    _longitudeController = TextEditingController();
    _priceController = TextEditingController();
    _arScaleController = TextEditingController();

    WidgetsBinding.instance.addPostFrameCallback((_) async {
      await _load();
    });
  }

  @override
  void dispose() {
    _titleController.dispose();
    _artistController.dispose();
    _descriptionController.dispose();
    _categoryController.dispose();
    _tagsController.dispose();
    _locationNameController.dispose();
    _latitudeController.dispose();
    _longitudeController.dispose();
    _priceController.dispose();
    _arScaleController.dispose();
    super.dispose();
  }

  Widget _buildDesktopSidebar(AppLocalizations l10n, Artwork art) {
    final hasTitle = _titleController.text.trim().isNotEmpty;
    final hasDescription = _descriptionController.text.trim().isNotEmpty;
    final hasCover = _nextCoverBytes != null ||
        (ArtworkMediaResolver.resolveCover(artwork: art) ?? '').isNotEmpty;
    final hasAr = !AppConfig.enableARViewer ||
        (_arEnabled && _arScaleController.text.trim().isNotEmpty);
    const contextType = DesktopCreatorContextType.artwork;

    final readinessItems = <DesktopCreatorReadinessItem>[
      DesktopCreatorReadinessItem(
        label: l10n.commonTitle,
        complete: hasTitle,
        icon: Icons.title,
      ),
      DesktopCreatorReadinessItem(
        label: l10n.commonDescription,
        complete: hasDescription,
        icon: Icons.subject_outlined,
      ),
      DesktopCreatorReadinessItem(
        label: l10n.commonCoverImage,
        complete: hasCover,
        icon: Icons.image_outlined,
      ),
      if (AppConfig.enableARViewer)
        DesktopCreatorReadinessItem(
          label: l10n.mapArReadyChipLabel,
          complete: hasAr,
          icon: Icons.view_in_ar_outlined,
        ),
    ];

    return ListView(
      padding: EdgeInsets.zero,
      children: [
        DesktopCreatorSidebarSection(
          title: l10n.collectionCreatorReadinessTitle,
          child: DesktopCreatorReadinessChecklist(
            items: readinessItems,
            contextType: contextType,
          ),
        ),
        const SizedBox(height: KubusSpacing.md),
        DesktopCreatorSidebarSection(
          title: l10n.commonActions,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              FilledButton.icon(
                onPressed: _isSaving ||
                        !_canEditArtwork(_resolveCurrentCollabRole(art))
                    ? null
                    : _save,
                icon: _isSaving
                    ? const SizedBox(
                        width: 18,
                        height: 18,
                        child: InlineLoading(tileSize: 6),
                      )
                    : const Icon(Icons.save),
                label: Text(l10n.commonSave),
              ),
            ],
          ),
        ),
        if (AppConfig.isFeatureEnabled('collabInvites')) ...[
          const SizedBox(height: KubusSpacing.md),
          DesktopCreatorCollaborationSection(
            title: l10n.collectionSettingsCollaboration,
            subtitle: l10n.collabPanelInviteHint,
            entityType: 'artwork',
            entityId: art.id,
            enabled: true,
            lockedMessage: l10n.collabPanelLoadFailed,
            myRole: _resolveCurrentCollabRole(art),
            contextType: contextType,
          ),
        ],
      ],
    );
  }

  Future<void> _load() async {
    final provider = context.read<ArtworkProvider>();
    final collabProvider = AppConfig.isFeatureEnabled('collabInvites')
        ? context.read<CollabProvider>()
        : null;
    final l10n = AppLocalizations.of(context);
    final id = widget.artworkId.trim();
    if (id.isEmpty) {
      setState(() {
        _loading = false;
        _error = l10n?.artworkNotFound;
      });
      return;
    }

    try {
      await provider.fetchArtworkIfNeeded(id);
      final artwork = provider.getArtworkById(id);
      if (artwork != null &&
          !artwork.isPublic &&
          !artwork.mediaPreviewProvided) {
        await provider.refreshArtworkDetailMetadata(id);
      }
      if (collabProvider != null) {
        unawaited(
          collabProvider.refreshCollaboratorsInBackground('artwork', id),
        );
      }
    } catch (_) {
      // Surface a friendly error; provider already logs in debug.
      _error = l10n?.artDetailLoadFailedMessage;
    } finally {
      if (mounted) {
        setState(() => _loading = false);
        _seedFromArtworkIfReady();
      }
    }
  }

  void _seedFromArtworkIfReady() {
    if (_seeded) return;
    final artwork = context.read<ArtworkProvider>().getArtworkById(
          widget.artworkId,
        );
    if (artwork == null) return;

    _titleController.text = artwork.title;
    // Only a recorded author is shown; the uploader is never pre-filled.
    _artistController.text = artwork.recordedArtist ?? '';
    _descriptionController.text = artwork.description;
    _categoryController.text = artwork.category;
    _tagsController.text = artwork.tags.join(', ');
    _locationNameController.text = (artwork.metadata?['locationName'] ??
            artwork.metadata?['location_name'] ??
            '')
        .toString();
    _latitudeController.text = artwork.position.latitude.toString();
    _longitudeController.text = artwork.position.longitude.toString();
    _priceController.text = artwork.price?.toString() ?? '';
    _arScaleController.text = artwork.arScale?.toString() ?? '';

    _arEnabled = artwork.arEnabled;

    final profileProvider = context.read<ProfileProvider>();
    final selfName = AuthoredBySelf.displayNameFor(
      profileProvider.currentUser,
    );
    if (selfName != null &&
        AuthoredBySelf.isAttributedTo(artwork, profileProvider.currentUser)) {
      _initialAuthoredBySelf = true;
      _authoredBySelf = true;
      // Keep the recorded cultural credit (it may be a pseudonym or the name
      // at the time of attribution). The profile name only stands in when
      // nothing is recorded, as the public author line does.
      _artistController.text = artwork.recordedArtist ?? selfName;
    }
    _seededArtistText = _artistController.text;
    _seeded = true;
    setState(() {});
  }

  void _setAuthoredBySelf(bool next, String? selfName) {
    if (next && selfName == null) return;
    setState(() {
      _authoredBySelf = next;
      if (next) _artistController.text = selfName!;
    });
  }

  Future<void> _pickCover() async {
    final l10n = AppLocalizations.of(context)!;
    try {
      final result = await FilePicker.platform.pickFiles(
        type: FileType.image,
        withData: true,
      );
      final file = (result != null && result.files.isNotEmpty)
          ? result.files.first
          : null;
      final bytes = file?.bytes;
      if (file == null || bytes == null) return;
      setState(() {
        _nextCoverBytes = Uint8List.fromList(bytes);
        _nextCoverName = file.name;
      });
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showKubusSnackBar(
        SnackBar(content: Text(l10n.commonActionFailedToast)),
      );
    }
  }

  Future<void> _pickModel() async {
    final l10n = AppLocalizations.of(context)!;
    try {
      final result = await FilePicker.platform.pickFiles(
        type: FileType.custom,
        allowedExtensions: ['glb', 'gltf', 'usdz', 'zip'],
        withData: true,
      );
      final file = (result != null && result.files.isNotEmpty)
          ? result.files.first
          : null;
      final bytes = file?.bytes;
      if (file == null || bytes == null) return;
      setState(() {
        _nextModelBytes = Uint8List.fromList(bytes);
        _nextModelName = file.name;
      });
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showKubusSnackBar(
        SnackBar(content: Text(l10n.commonActionFailedToast)),
      );
    }
  }

  Future<Map<String, dynamic>> _uploadFile({
    required List<int> fileBytes,
    required String fileName,
    required String fileType,
    Map<String, String>? metadata,
  }) {
    final inject = widget.uploadFile;
    if (inject != null) {
      return inject(
        fileBytes: fileBytes,
        fileName: fileName,
        fileType: fileType,
        metadata: metadata,
      );
    }
    return BackendApiService().uploadFile(
      fileBytes: fileBytes,
      fileName: fileName,
      fileType: fileType,
      metadata: metadata,
    );
  }

  Future<void> _save() async {
    if (_isSaving) return;

    final l10n = AppLocalizations.of(context)!;
    final messenger = ScaffoldMessenger.of(context);
    final provider = context.read<ArtworkProvider>();
    final profileProvider = context.read<ProfileProvider>();
    final refresh = context.read<AppRefreshProvider>();
    // Navigation handles are taken before any await: the in-shell stack and
    // the route are the ones this editor was opened into.
    final shellScope = DesktopShellScope.of(context);
    final navigator = Navigator.of(context);
    final artwork = provider.getArtworkById(widget.artworkId);
    if (artwork == null) {
      messenger.showKubusSnackBar(
        SnackBar(content: Text(l10n.commonSomethingWentWrong)),
      );
      return;
    }

    if (profileProvider.isSignedIn != true) {
      messenger.showKubusSnackBar(
        SnackBar(content: Text(l10n.communityCommentAuthRequiredToast)),
      );
      return;
    }

    final title = _titleController.text.trim();
    final description = _descriptionController.text.trim();
    if (title.isEmpty || description.isEmpty) {
      messenger.showKubusSnackBar(
        SnackBar(content: Text(l10n.commonActionFailedToast)),
      );
      return;
    }

    final updates = <String, dynamic>{};
    if (title != artwork.title) updates['title'] = title;
    // Authorship is explicit: a blank field clears it (unattributed) and is
    // never replaced with the current account.
    // An untouched field (still as seeded) never rewrites the recorded credit.
    final artistName = _artistController.text.trim() == _seededArtistText.trim()
        ? null
        : artistNameUpdateFor(artwork, _artistController.text);
    if (artistName != null) updates['artistName'] = artistName;
    // Only the signed-in account's own declaration is ever sent, as a bare
    // flag: the backend resolves the account from the session.
    final selfAllowed = AuthoredBySelf.displayNameFor(
          profileProvider.currentUser,
        ) !=
        null;
    final selfFlag = AuthoredBySelf.updateFlagFor(
      initial: _initialAuthoredBySelf,
      current: _authoredBySelf && selfAllowed,
    );
    if (selfFlag != null) updates['authoredBySelf'] = selfFlag;
    if (description != artwork.description) {
      updates['description'] = description;
    }

    final category = _categoryController.text.trim();
    if (category.isNotEmpty && category != artwork.category) {
      updates['category'] = category;
    }

    final tagsRaw = _tagsController.text.trim();
    if (tagsRaw.isNotEmpty) {
      final tags = tagsRaw
          .split(',')
          .map((t) => t.trim())
          .where((t) => t.isNotEmpty)
          .toList(growable: false);
      if (!listEquals(tags, artwork.tags)) {
        updates['tags'] = tags;
      }
    } else if (artwork.tags.isNotEmpty) {
      updates['tags'] = <String>[];
    }

    final lat = double.tryParse(_latitudeController.text.trim());
    final lng = double.tryParse(_longitudeController.text.trim());
    if (lat != null && lng != null) {
      if (lat != artwork.position.latitude) updates['latitude'] = lat;
      if (lng != artwork.position.longitude) updates['longitude'] = lng;
    }

    final locationName = _locationNameController.text.trim();
    final currentLocationName = (artwork.metadata?['locationName'] ??
            artwork.metadata?['location_name'] ??
            '')
        .toString()
        .trim();
    if (locationName.isNotEmpty && locationName != currentLocationName) {
      updates['locationName'] = locationName;
    }

    final nextPriceRaw = _priceController.text.trim();
    final nextPrice =
        nextPriceRaw.isEmpty ? null : double.tryParse(nextPriceRaw);
    if (nextPriceRaw.isNotEmpty && nextPrice == null) {
      messenger.showKubusSnackBar(
        SnackBar(content: Text(l10n.commonActionFailedToast)),
      );
      return;
    }
    if (nextPrice != artwork.price) {
      updates['price'] = nextPrice;
    }

    final nextArScaleRaw = _arScaleController.text.trim();
    final nextArScale =
        nextArScaleRaw.isEmpty ? null : double.tryParse(nextArScaleRaw);
    if (nextArScaleRaw.isNotEmpty && nextArScale == null) {
      messenger.showKubusSnackBar(
        SnackBar(content: Text(l10n.commonActionFailedToast)),
      );
      return;
    }
    if (nextArScale != artwork.arScale) {
      updates['arScale'] = nextArScale;
    }

    if (_arEnabled != artwork.arEnabled) {
      updates['isAREnabled'] = _arEnabled;
    }

    final hasUploads =
        _nextCoverBytes != null || (_arEnabled && _nextModelBytes != null);
    if (updates.isEmpty && !hasUploads) {
      // Nothing differs from the saved record: there is nothing to send and
      // nothing to announce, so just leave the way the editor was opened.
      _closeEditor(shellScope: shellScope, navigator: navigator);
      return;
    }

    setState(() => _isSaving = true);

    try {
      if (_nextCoverBytes != null) {
        final upload = await _uploadFile(
          fileBytes: _nextCoverBytes!,
          fileName: _nextCoverName ?? 'artwork_cover.jpg',
          fileType: 'image',
          metadata: const {
            'uploadFolder': 'artworks/covers',
            'source': 'artwork_edit',
          },
        );
        final coverUrl = (upload['uploadedUrl'] as String?) ??
            (upload['data']?['url'] as String?);
        final coverCid =
            (upload['cid'] as String?) ?? (upload['data']?['cid'] as String?);
        if (coverUrl != null && coverUrl.isNotEmpty) {
          updates['imageUrl'] = coverUrl;
        }
        if (coverCid != null && coverCid.isNotEmpty) {
          updates['imageCid'] = coverCid;
        }
      }

      if (_arEnabled && _nextModelBytes != null) {
        final upload = await _uploadFile(
          fileBytes: _nextModelBytes!,
          fileName: _nextModelName ?? 'ar_model.glb',
          fileType: 'model',
          metadata: const {
            'uploadFolder': 'ar/models',
            'source': 'artwork_edit',
          },
        );
        final modelUrl = (upload['uploadedUrl'] as String?) ??
            (upload['data']?['url'] as String?);
        final modelCid =
            (upload['cid'] as String?) ?? (upload['data']?['cid'] as String?);
        if (modelUrl != null && modelUrl.isNotEmpty) {
          updates['model3DURL'] = modelUrl;
        }
        if (modelCid != null && modelCid.isNotEmpty) {
          updates['model3DCID'] = modelCid;
        }
      }

      final result = await provider.saveArtwork(widget.artworkId, updates);

      if (result.status == ArtworkUpdateStatus.alreadyInFlight) {
        // The first request is still running and will report for itself.
        return;
      }

      if (!result.succeeded) {
        // The write did not happen: say so, keep the editor and every field
        // the user typed, and do not leave.
        messenger.showKubusSnackBar(
          SnackBar(
            content: Text(_failureMessage(l10n, result.failure, result.hold)),
          ),
        );
        return;
      }

      // The backend accepted the write. This part must not depend on the
      // editor still being on screen: the user may have navigated away while
      // the request ran, and the portfolio still has to learn about the edit.
      refresh.triggerPortfolio();
      messenger.showKubusSnackBar(
        SnackBar(content: Text(l10n.commonSavedToast)),
      );
      if (!mounted) return;
      _closeEditor(shellScope: shellScope, navigator: navigator);
    } catch (error) {
      if (!mounted) return;
      messenger.showKubusSnackBar(
        SnackBar(
          content: Text(
            _failureMessage(
              l10n,
              classifyArtworkUpdateFailure(error),
              error is ArtworkEditorialHoldException ? error : null,
            ),
          ),
        ),
      );
    } finally {
      if (mounted) {
        setState(() => _isSaving = false);
      }
    }
  }

  /// A contextual message for a failed save, drawn from existing strings.
  String _failureMessage(
    AppLocalizations l10n,
    ArtworkUpdateFailure? failure,
    ArtworkEditorialHoldException? hold,
  ) {
    switch (failure) {
      case ArtworkUpdateFailure.editorialHold:
        return hold == null
            ? l10n.artworkPublishHeldGeneric
            : artworkEditorialHoldMessage(l10n, hold);
      case ArtworkUpdateFailure.unauthorized:
        return l10n.communityCommentAuthRequiredToast;
      case ArtworkUpdateFailure.forbidden:
        return l10n.activationActionUnauthorizedToast;
      case ArtworkUpdateFailure.network:
      case ArtworkUpdateFailure.timeout:
        return l10n.commonNetworkErrorToast;
      case ArtworkUpdateFailure.rateLimited:
        return l10n.stateRateLimitDescription;
      case ArtworkUpdateFailure.conflict:
      case ArtworkUpdateFailure.rejected:
      case ArtworkUpdateFailure.server:
      case ArtworkUpdateFailure.unknown:
      case null:
        return l10n.commonActionFailedToast;
    }
  }

  /// Closes the editor through the navigation that opened it.
  ///
  /// The desktop workspace is not a Navigator route: it lives in the shell's
  /// own screen stack, so `Navigator.pop` would remove the route hosting the
  /// whole shell (a black screen). It is closed through the shell scope.
  /// A standalone editor is a route of its own and closes through its
  /// Navigator, but never the last route. A bodyOnly editor renders no Save of
  /// its own and leaves navigation to its host, so it closes nothing.
  void _closeEditor({
    required DesktopShellScope? shellScope,
    required NavigatorState navigator,
  }) {
    switch (widget.chrome) {
      case ArtworkEditChrome.workspace:
        if (shellScope != null) {
          // Never fall back to the Navigator here: with a shell present its
          // only route is the shell itself.
          shellScope.popScreen();
        } else if (navigator.canPop()) {
          navigator.pop();
        }
      case ArtworkEditChrome.standalone:
        if (navigator.canPop()) navigator.pop();
      case ArtworkEditChrome.bodyOnly:
        break;
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final scheme = Theme.of(context).colorScheme;

    final provider = context.watch<ArtworkProvider>();
    final profileProvider = context.watch<ProfileProvider>();
    final selfName = AuthoredBySelf.displayNameFor(
      profileProvider.currentUser,
    );
    final authoredBySelf = _authoredBySelf && selfName != null;
    if (AppConfig.isFeatureEnabled('collabInvites')) {
      context.watch<CollabProvider>();
    }
    final artwork = provider.getArtworkById(widget.artworkId);
    _seedFromArtworkIfReady();

    final art = artwork;
    final coverUrl =
        art == null ? null : ArtworkMediaResolver.resolveCover(artwork: art);

    final Widget? body = art == null
        ? null
        : ListView(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 24),
            children: [
              if (kIsWeb &&
                  _canSpatialUpload &&
                  art.id == ArtworkSpatialUploadScreen.pilotArtworkId) ...[
                DetailCard(
                  child: ListTile(
                    leading: const Icon(Icons.view_in_ar_outlined),
                    title: Text(l10n.spatialDraftUploadTitle),
                    subtitle: Text(l10n.spatialDraftUploadEditorSummary),
                    trailing: const Icon(Icons.chevron_right),
                    onTap: _isSaving
                        ? null
                        : () {
                            final check = _spatialUploadCheck;
                            if (check == null || !_canSpatialUpload) return;
                            Navigator.of(context).push(
                              MaterialPageRoute<void>(
                                builder: (_) => ArtworkSpatialUploadScreen(
                                  artworkId: art.id,
                                  accountKey: check.$2,
                                  posterUrl: MediaUrlResolver.resolveDisplayUrl(
                                      art.imageUrl),
                                ),
                              ),
                            );
                          },
                  ),
                ),
                const SizedBox(height: DetailSpacing.md),
              ],
              DetailCard(
                padding: const EdgeInsets.all(DetailSpacing.md),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            l10n.commonCoverImage,
                            style: DetailTypography.sectionTitle(context),
                          ),
                        ),
                        // Replace action only once there is a cover: an
                        // empty slot already offers its one upload button.
                        if (_nextCoverBytes != null ||
                            (coverUrl != null && coverUrl.isNotEmpty) ||
                            art.mediaPreview?.cover != null)
                          IconButton(
                            onPressed: _isSaving ? null : _pickCover,
                            icon: const Icon(Icons.edit_outlined),
                            tooltip: l10n.commonEdit,
                          ),
                      ],
                    ),
                    const SizedBox(height: DetailSpacing.md),
                    AspectRatio(
                      aspectRatio: 16 / 9,
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(DetailRadius.md),
                        child: _nextCoverBytes != null
                            ? Image.memory(_nextCoverBytes!, fit: BoxFit.cover)
                            : !art.isPublic
                                ? ArtworkPrivatePreviewImage(
                                    artworkId: art.id,
                                    isPublic: false,
                                    slot: 'cover',
                                    descriptor: art.mediaPreview,
                                    descriptorProvided:
                                        art.mediaPreviewProvided,
                                    fit: BoxFit.cover,
                                    publicFallback: Container(
                                      color: scheme.surfaceContainerHighest,
                                      child: Icon(
                                        Icons.image_not_supported,
                                        color: scheme.outline,
                                      ),
                                    ),
                                  )
                                : (coverUrl != null && coverUrl.isNotEmpty)
                                    ? Image.network(
                                        coverUrl,
                                        fit: BoxFit.cover,
                                        errorBuilder: (_, __, ___) => Container(
                                          color: scheme.surfaceContainerHighest,
                                          child: Icon(
                                            Icons.image_not_supported,
                                            color: scheme.outline,
                                          ),
                                        ),
                                      )
                                    // No cover yet: the work's own slot is
                                    // a studio-coloured media field that
                                    // offers the one action it needs.
                                    : KubusAtmosphere(
                                        key: const ValueKey<String>(
                                          'artwork_edit_empty_cover',
                                        ),
                                        accent: KubusColorRoles.of(
                                          context,
                                        ).web3ArtistStudioAccent,
                                        glyph: Icons.image_outlined,
                                        glyphAlignment: Alignment.bottomRight,
                                        framed: false,
                                        child: Center(
                                          child: KubusButton(
                                            onPressed:
                                                _isSaving ? null : _pickCover,
                                            icon: Icons
                                                .add_photo_alternate_outlined,
                                            label:
                                                l10n.mapMarkerDialogUploadCover,
                                            variant:
                                                KubusButtonVariant.secondary,
                                          ),
                                        ),
                                      ),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: DetailSpacing.lg),
              TextField(
                controller: _titleController,
                enabled: !_isSaving,
                decoration: InputDecoration(labelText: l10n.commonTitle),
              ),
              const SizedBox(height: DetailSpacing.md),
              TextField(
                controller: _artistController,
                enabled: !_isSaving,
                readOnly: authoredBySelf,
                textCapitalization: TextCapitalization.words,
                maxLength: 255,
                decoration: InputDecoration(
                  labelText: l10n.artworkEditArtistLabel,
                  helperText: authoredBySelf
                      ? l10n.artworkAuthoredBySelfFieldHelper
                      : l10n.artworkEditArtistHelper,
                  helperMaxLines: 3,
                ),
              ),
              AuthoredBySelfToggle(
                value: authoredBySelf,
                profileName: selfName,
                enabled: !_isSaving,
                onChanged: (next) => _setAuthoredBySelf(next, selfName),
              ),
              const SizedBox(height: DetailSpacing.md),
              TextField(
                controller: _descriptionController,
                enabled: !_isSaving,
                maxLines: 5,
                decoration: InputDecoration(labelText: l10n.commonDescription),
              ),
              const SizedBox(height: DetailSpacing.md),
              TextField(
                controller: _categoryController,
                enabled: !_isSaving,
                decoration: InputDecoration(
                  labelText: l10n.mapMarkerDialogCategoryLabel,
                ),
              ),
              const SizedBox(height: DetailSpacing.md),
              TextField(
                controller: _tagsController,
                enabled: !_isSaving,
                decoration: InputDecoration(
                  hintText: l10n.communitySearchSheetHintTags,
                ),
              ),
              const SizedBox(height: DetailSpacing.lg),
              DetailCard(
                padding: const EdgeInsets.all(DetailSpacing.md),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      l10n.commonPrice,
                      style: DetailTypography.sectionTitle(context),
                    ),
                    const SizedBox(height: DetailSpacing.sm),
                    Row(
                      children: [
                        Expanded(
                          child: TextField(
                            controller: _priceController,
                            enabled: !_isSaving,
                            keyboardType: TextInputType.number,
                            decoration: InputDecoration(
                              labelText: l10n.commonPrice,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              const SizedBox(height: DetailSpacing.lg),
              DetailCard(
                padding: const EdgeInsets.all(DetailSpacing.md),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      l10n.exhibitionCreatorLocationLabel,
                      style: DetailTypography.sectionTitle(context),
                    ),
                    const SizedBox(height: DetailSpacing.md),
                    TextField(
                      controller: _locationNameController,
                      enabled: !_isSaving,
                      decoration: InputDecoration(
                        labelText: l10n.exhibitionCreatorLocationLabel,
                      ),
                    ),
                    const SizedBox(height: DetailSpacing.md),
                    Row(
                      children: [
                        Expanded(
                          child: TextField(
                            controller: _latitudeController,
                            enabled: !_isSaving,
                            keyboardType: TextInputType.number,
                            decoration: InputDecoration(
                              labelText: l10n.mapMarkerDialogLatitudeLabel,
                            ),
                          ),
                        ),
                        const SizedBox(width: DetailSpacing.md),
                        Expanded(
                          child: TextField(
                            controller: _longitudeController,
                            enabled: !_isSaving,
                            keyboardType: TextInputType.number,
                            decoration: InputDecoration(
                              labelText: l10n.mapMarkerDialogLongitudeLabel,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              const SizedBox(height: DetailSpacing.lg),
              if (AppConfig.enableARViewer) ...[
                DetailCard(
                  padding: const EdgeInsets.all(DetailSpacing.md),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Expanded(
                            child: Text(
                              l10n.mapArReadyChipLabel,
                              style: DetailTypography.sectionTitle(context),
                            ),
                          ),
                          Switch(
                            value: _arEnabled,
                            onChanged: _isSaving
                                ? null
                                : (v) => setState(() => _arEnabled = v),
                          ),
                        ],
                      ),
                      const SizedBox(height: DetailSpacing.sm),
                      Row(
                        children: [
                          Expanded(
                            child: TextField(
                              controller: _arScaleController,
                              enabled: !_isSaving,
                              keyboardType: TextInputType.number,
                              decoration: InputDecoration(
                                labelText: l10n.arDetailScaleLabel,
                              ),
                            ),
                          ),
                          const SizedBox(width: DetailSpacing.md),
                          IconButton(
                            onPressed:
                                _isSaving || !_arEnabled ? null : _pickModel,
                            icon: const Icon(Icons.upload_file),
                            tooltip: l10n.commonEdit,
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: DetailSpacing.lg),
              ],
              if (!widget.isEmbedded &&
                  AppConfig.isFeatureEnabled('collabInvites')) ...[
                CollaborationPanel(
                  entityType: 'artwork',
                  entityId: art.id,
                  myRole: _resolveCurrentCollabRole(art),
                ),
                const SizedBox(height: DetailSpacing.lg),
              ],
              if (!widget.isEmbedded)
                FilledButton.icon(
                  onPressed: _isSaving ||
                          !_canEditArtwork(_resolveCurrentCollabRole(art))
                      ? null
                      : _save,
                  icon: _isSaving
                      ? const SizedBox(
                          width: 18,
                          height: 18,
                          child: InlineLoading(tileSize: 6),
                        )
                      : const Icon(Icons.save),
                  label: Text(l10n.commonSave),
                ),
            ],
          );

    Widget content;
    if (_loading) {
      content = const Center(child: InlineLoading());
    } else if (_error != null) {
      content = Center(
        child: Padding(
          padding: const EdgeInsets.all(DetailSpacing.xl),
          child: Text(_error!, textAlign: TextAlign.center),
        ),
      );
    } else if (artwork == null) {
      content = Center(child: Text(l10n.artworkNotFound));
    } else {
      content = body!;
    }

    // Exactly one chrome owner. The workspace variant builds the single
    // creator-shell header (back, title, subject actions) and the sidebar;
    // bodyOnly builds neither, because its host already has them.
    if (widget.chrome == ArtworkEditChrome.workspace && art != null) {
      final shellScope = DesktopShellScope.of(context);
      return DesktopCreatorShell(
        title: art.title.isNotEmpty ? art.title : l10n.commonEdit,
        subtitle: l10n.exhibitionCreatorBasicsTitle,
        onBack: shellScope?.popScreen,
        backTooltip: l10n.commonBack,
        actions: [
          CreatorSubjectActionsButton(
            title: art.title.isNotEmpty ? art.title : l10n.commonUntitled,
            subtitle: l10n.commonActions,
            actions: _buildSubjectActions(art),
          ),
        ],
        mainContent: content,
        sidebar: _buildDesktopSidebar(l10n, art),
      );
    }

    if (widget.chrome == ArtworkEditChrome.workspace) {
      // Loading, failed or not found: there is no artwork to title the shell
      // with, but the way back must not disappear with it.
      final shellScope = DesktopShellScope.of(context);
      return Container(
        color: scheme.surface,
        child: Column(
          children: [
            if (!KubusIslandScope.railHasBackOf(context))
              Align(
                alignment: AlignmentDirectional.centerStart,
                child: Padding(
                  padding: const EdgeInsets.all(DetailSpacing.sm),
                  child: IconButton(
                    onPressed: shellScope?.popScreen,
                    icon: const Icon(Icons.arrow_back),
                    tooltip: l10n.commonBack,
                  ),
                ),
              ),
            Expanded(child: content),
          ],
        ),
      );
    }

    if (widget.chrome != ArtworkEditChrome.standalone) {
      return Container(color: scheme.surface, child: content);
    }

    return AnimatedGradientBackground(
      child: Scaffold(
        backgroundColor: Colors.transparent,
        appBar: AppBar(
          backgroundColor: Colors.transparent,
          elevation: 0,
          title: Text(l10n.commonEdit),
          actions: [
            if (art != null)
              CreatorSubjectActionsButton(
                title: art.title.isNotEmpty ? art.title : l10n.commonUntitled,
                subtitle: l10n.commonActions,
                actions: _buildSubjectActions(art),
              ),
            IconButton(
              onPressed: _isSaving || _loading ? null : _save,
              icon: const Icon(Icons.check),
              tooltip: l10n.commonSave,
            ),
          ],
        ),
        body: content,
      ),
    );
  }
}
