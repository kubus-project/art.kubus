import 'dart:async';

import 'package:art_kubus/models/artwork.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:latlong2/latlong.dart';
import 'package:provider/provider.dart';

import 'package:art_kubus/l10n/app_localizations.dart';

import '../../config/config.dart';
import '../../providers/artwork_provider.dart';
import '../../providers/app_refresh_provider.dart';
import '../../providers/collab_provider.dart';
import '../../providers/profile_provider.dart';
import '../../services/backend_api_service.dart';
import '../../services/profile_package_mutation_tracker.dart';
import '../../services/public_entity_load_outcome.dart';
import '../../services/share/share_service.dart';
import '../../services/share/share_types.dart';
import '../../utils/artwork_authorship.dart';
import '../../utils/artwork_editorial_hold_message.dart';
import '../../utils/authored_by_self.dart';
import '../../utils/artwork_media_resolver.dart';
import '../../utils/artwork_navigation.dart';
import '../../utils/kubus_family_tokens.dart';
import '../../utils/wallet_utils.dart';
import '../../widgets/authored_by_self_toggle.dart';
import '../../widgets/creator/flat/creator_fields.dart';
import '../../widgets/creator/flat/creator_no_access.dart';
import '../../widgets/creator/flat/creator_frame.dart';
import '../../widgets/creator/flat/creator_list_row.dart';
import '../../widgets/creator/flat/creator_place_map.dart';
import '../../widgets/creator/flat/unsaved_guard.dart';
import '../../widgets/collaboration_panel.dart';
import '../../widgets/common/subject_options_sheet.dart';
import '../../widgets/common/artwork_cover_fallback.dart';
import '../../widgets/common/kubus_cached_image.dart';
import '../../widgets/common/kubus_family_brand.dart';
import '../../widgets/common/kubus_glyph.dart';
import '../../utils/kubus_color_roles.dart';
import '../../utils/media_url_resolver.dart';
import '../../widgets/artwork_private_preview_image.dart';
import '../../widgets/glass_components.dart';
import '../../widgets/home/home_parts.dart';
import '../../widgets/public_entity_not_found_body.dart';
import '../../widgets/states/kubus_product_states.dart';
import '../../widgets/spatial/spatial_account_rebuild.dart';
import '../desktop/desktop_shell.dart';
import '../spatial/artwork_spatial_upload_screen.dart';
import '../web3/artist/artwork_ar_manager_screen.dart';
import 'package:art_kubus/widgets/kubus_snackbar.dart';
import '../../widgets/common/kubus_stock_icon.dart';

/// Who owns this editor's screen chrome — the back affordance, the screen
/// title and the top-level actions.
///
/// It is an explicit, typed decision made by the caller, not something inferred
/// from screen width. Inference is what produced the duplicated title and the
/// two back buttons: the desktop shell wrapped the editor in a sub-screen
/// header *and* the editor, seeing a wide window, built its own creator-shell
/// header inside it.
enum ArtworkEditChrome {
  /// A pushed route of its own: the editor owns one CreatorFrame with its
  /// title, subject actions and Save.
  standalone,

  /// The desktop creator workspace uses one shared CreatorFrame. The shell
  /// supplies Back; the caller must not add another title or Back control.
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
  bool _loadFailed = false;
  bool _recordGone = false;
  bool _permissionDenied = false;
  bool _seeded = false;
  int _reveal = 0;
  int _currentStep = 0;
  String? _problem;
  bool _saveAccepted = false;
  final _formKey = GlobalKey<FormState>();

  Uint8List? _nextCoverBytes;
  String? _nextCoverName;
  Uint8List? _nextModelBytes;
  String? _nextModelName;

  bool _isSaving = false;
  bool _changingPublication = false;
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

  /// Whose words and files these are. A sign-out keeps them for the same
  /// person's return; another account starts from the record again.
  String _draftAccount = BackendApiService().authAccountKey;

  /// Counts every change of who is signed in, a sign-out included. A file
  /// chosen before one never reaches the form after it.
  int _identityChanges = 0;

  /// The reading that counts; an earlier one that ends late says nothing.
  int _loadRun = 0;
  (String, String)? _loadedFor;

  (String, String) get _viewer => (
        BackendApiService().pendingAuthAccountKey,
        context.read<ProfileProvider>().currentUser?.id ?? '',
      );

  /// What may be read and edited here depends on who asks, so the page reads
  /// again for each person. The same person's typed words stay.
  void _reloadForViewer() {
    if (_loadedFor == null || _loadedFor == _viewer) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && _loadedFor != _viewer) unawaited(_load());
    });
  }

  @override
  void onAccountIdentityChanged() {
    _identityChanges++;
    final account = BackendApiService().pendingAuthAccountKey;
    if (account.isNotEmpty && account != _draftAccount) {
      final hadOwner = _draftAccount.isNotEmpty;
      _draftAccount = account;
      if (hadOwner) {
        _nextCoverBytes = null;
        _nextCoverName = null;
        _nextModelBytes = null;
        _nextModelName = null;
        _initialAuthoredBySelf = false;
        _authoredBySelf = false;
        _problem = null;
        _seeded = false;
      }
    }
    _reloadForViewer();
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
    _reloadForViewer();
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
        label: l10n.artworkCreatorOpenArtwork,
        onSelected: () {
          unawaited(openArtwork(context, artwork.id, source: 'artwork_edit'));
        },
      ),
      // Only what others can open can be sent, as on the artwork's page.
      if (artwork.isPublic && artwork.isActive)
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
          label: l10n.artistGalleryDeleteArtworkTitle,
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
    if (artwork.viewerIsOwner == true) return 'owner';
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
      final viewerId = profile.currentUser?.id.trim() ?? '';
      if (viewerId.isNotEmpty && member.userId == viewerId) {
        return member.role;
      }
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
    if (_changingPublication) return;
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
        SnackBar(content: Text(l10n.activationActionUnauthorizedToast)),
      );
      return;
    }
    if (!_canEditArtwork(_resolveCurrentCollabRole(artwork))) {
      messenger.showKubusSnackBar(
        SnackBar(content: Text(l10n.activationActionUnauthorizedToast)),
      );
      return;
    }

    _changingPublication = true;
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
      _changingPublication = false;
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
        content: KubusFamilyBrandText(
          l10n.artistGalleryDeleteConfirmBody(artwork.title),
        ),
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
        SnackBar(content: Text(l10n.activationActionUnauthorizedToast)),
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
        SnackBar(
          content: KubusFamilyBrandText(
            l10n.artistGalleryDeletedToast(artwork.title),
          ),
        ),
      );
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

  Widget _coverPreview(AppLocalizations l10n, Artwork art) {
    final coverUrl = ArtworkMediaResolver.resolveCover(artwork: art);
    final fallback = ArtworkCoverFallback(recordId: art.id);
    Widget image;
    if (_nextCoverBytes != null) {
      image = Image.memory(_nextCoverBytes!, fit: BoxFit.cover);
    } else if (!art.isPublic) {
      image = ArtworkPrivatePreviewImage(
        artworkId: art.id,
        isPublic: false,
        slot: 'cover',
        descriptor: art.mediaPreview,
        descriptorProvided: art.mediaPreviewProvided,
        fit: BoxFit.cover,
        publicFallback: fallback,
      );
    } else if (coverUrl != null && coverUrl.trim().isNotEmpty) {
      image = KubusCachedImage(
        imageUrl: coverUrl,
        fit: BoxFit.cover,
        semanticLabel: l10n.commonCoverImage,
        errorBuilder: (_, __, ___) => fallback,
      );
    } else {
      image = fallback;
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        AspectRatio(
          aspectRatio: 16 / 9,
          child: ClipRect(child: image),
        ),
        const SizedBox(height: KubusSpace.s13),
        CreatorPickBox<Uint8List>(
          label: l10n.commonCoverImage,
          value: _nextCoverBytes,
          text: _nextCoverName ?? l10n.mapMarkerDialogUploadCover,
          onPick: _isSaving ? () {} : _pickCover,
          onClear: _nextCoverBytes == null
              ? null
              : () => setState(() {
                    _nextCoverBytes = null;
                    _nextCoverName = null;
                    _saveAccepted = false;
                    _problem = null;
                  }),
          clearLabel: l10n.commonCancel,
        ),
      ],
    );
  }

  Widget _basics(AppLocalizations l10n, Artwork art, String? selfName) {
    final authoredBySelf = _authoredBySelf && selfName != null;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _coverPreview(l10n, art),
        const SizedBox(height: KubusSpace.s21),
        CreatorTextBox(
          label: l10n.commonTitle,
          controller: _titleController,
          enabled: !_isSaving,
          validator: (value) => (value ?? '').trim().isEmpty
              ? l10n.artworkCreatorTitleRequired
              : null,
          onChanged: (_) => _changed(),
        ),
        const SizedBox(height: KubusSpace.s21),
        CreatorTextBox(
          label: l10n.artworkEditArtistLabel,
          controller: _artistController,
          enabled: !_isSaving && !authoredBySelf,
          readOnly: authoredBySelf,
          helper: authoredBySelf
              ? l10n.artworkEditArtistLockedHelper
              : l10n.artworkEditArtistHelper,
          maxLength: 255,
          textCapitalization: TextCapitalization.words,
          onChanged: (_) => _changed(),
        ),
        const SizedBox(height: KubusSpace.s8),
        AuthoredBySelfToggle(
          value: authoredBySelf,
          profileName: selfName,
          enabled: !_isSaving,
          onChanged: (next) => _setAuthoredBySelf(next, selfName),
        ),
        const SizedBox(height: KubusSpace.s21),
        CreatorTextBox(
          label: l10n.commonDescription,
          controller: _descriptionController,
          enabled: !_isSaving,
          maxLines: 5,
          validator: (value) => (value ?? '').trim().isEmpty
              ? l10n.artworkDraftTitleDescriptionRequired
              : null,
          onChanged: (_) => _changed(),
        ),
        if (kIsWeb &&
            _canSpatialUpload &&
            art.id == ArtworkSpatialUploadScreen.pilotArtworkId) ...[
          const SizedBox(height: KubusSpace.s21),
          CreatorListRow(
            title: l10n.spatialDraftUploadTitle,
            meta: l10n.spatialDraftUploadEditorSummary,
            thumb: const KubusStockIcon(Icons.view_in_ar_outlined),
            trailing: const [KubusStockIcon(Icons.chevron_right)],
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
                          posterUrl:
                              MediaUrlResolver.resolveDisplayUrl(art.imageUrl),
                        ),
                      ),
                    );
                  },
          ),
        ],
      ],
    );
  }

  Widget _place(AppLocalizations l10n) {
    final latitude = _parseNumber(_latitudeController.text);
    final longitude = _parseNumber(_longitudeController.text);
    final point = latitude == null || longitude == null
        ? null
        : LatLng(latitude, longitude);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        CreatorPlaceMap(point: point, onPick: _pickPoint),
        const SizedBox(height: KubusSpace.s21),
        CreatorTextBox(
          label: l10n.exhibitionCreatorLocationLabel,
          controller: _locationNameController,
          enabled: !_isSaving,
          onChanged: (_) => _changed(),
        ),
        const SizedBox(height: KubusSpace.s21),
        CreatorTextBox(
          label: l10n.mapMarkerDialogLatitudeLabel,
          controller: _latitudeController,
          enabled: !_isSaving,
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          onChanged: (_) => _changed(),
        ),
        const SizedBox(height: KubusSpace.s21),
        CreatorTextBox(
          label: l10n.mapMarkerDialogLongitudeLabel,
          controller: _longitudeController,
          enabled: !_isSaving,
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          onChanged: (_) => _changed(),
        ),
      ],
    );
  }

  Widget _review(AppLocalizations l10n) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        CreatorTextBox(
          label: l10n.mapMarkerDialogCategoryLabel,
          controller: _categoryController,
          enabled: !_isSaving,
          onChanged: (_) => _changed(),
        ),
        const SizedBox(height: KubusSpace.s21),
        CreatorTextBox(
          label: l10n.artworkCreatorTags,
          controller: _tagsController,
          hint: l10n.artworkCreatorTagsHint,
          enabled: !_isSaving,
          onChanged: (_) => _changed(),
        ),
        if (AppConfig.web3Enabled) ...[
          const SizedBox(height: KubusSpace.s21),
          CreatorTextBox(
            label: l10n.commonPrice,
            controller: _priceController,
            enabled: !_isSaving,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            onChanged: (_) => _changed(),
          ),
        ],
        if (AppConfig.enableARViewer) ...[
          const SizedBox(height: KubusSpace.s21),
          CreatorChoice<bool>(
            label: l10n.mapArReadyChipLabel,
            options: [(true, l10n.commonOn), (false, l10n.commonOff)],
            selected: _arEnabled,
            onSelected: _isSaving
                ? null
                : (value) => setState(() {
                      _arEnabled = value;
                      _saveAccepted = false;
                      _problem = null;
                    }),
          ),
          if (_arEnabled) ...[
            const SizedBox(height: KubusSpace.s21),
            CreatorTextBox(
              label: l10n.arDetailScaleLabel,
              controller: _arScaleController,
              enabled: !_isSaving,
              keyboardType:
                  const TextInputType.numberWithOptions(decimal: true),
              onChanged: (_) => _changed(),
            ),
            const SizedBox(height: KubusSpace.s21),
            CreatorPickBox<Uint8List>(
              label: l10n.arDetailModelLabel,
              value: _nextModelBytes,
              text: _nextModelName ??
                  (_nextModelBytes == null
                      ? l10n.arCreateSelectModelButton
                      : l10n.commonEdit),
              onPick: _isSaving ? () {} : _pickModel,
              onClear: _nextModelBytes == null
                  ? null
                  : () => setState(() {
                        _nextModelBytes = null;
                        _nextModelName = null;
                        _saveAccepted = false;
                        _problem = null;
                      }),
              clearLabel: l10n.commonCancel,
            ),
          ],
        ],
      ],
    );
  }

  Widget _aside(AppLocalizations l10n, Artwork art) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Wrap(
            spacing: KubusSpace.s21,
            children: [
              for (final action in _buildSubjectActions(art))
                CreatorLink(
                  key: Key('artwork_edit_${action.id}'),
                  label: action.label,
                  isDestructive: action.isDestructive,
                  onPressed: action.onSelected,
                ),
            ],
          ),
          if (AppConfig.isFeatureEnabled('collabInvites')) ...[
            const SizedBox(height: KubusSpace.s34),
            CollaborationPanel(
              entityType: 'artwork',
              entityId: art.id,
              myRole: _resolveCurrentCollabRole(art),
            ),
          ],
        ],
      );

  Widget _footer(AppLocalizations l10n, Artwork art) {
    final canEdit = _canEditArtwork(_resolveCurrentCollabRole(art));
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (_problem != null) ...[
          CreatorProblem(_problem!),
          const SizedBox(height: KubusSpace.s13),
        ],
        Wrap(
          alignment: WrapAlignment.spaceBetween,
          crossAxisAlignment: WrapCrossAlignment.center,
          spacing: KubusSpace.s13,
          runSpacing: KubusSpace.s13,
          children: [
            if (_currentStep > 0)
              CreatorLink(
                label: l10n.commonBack,
                isInkAction: true,
                onPressed:
                    _isSaving ? null : () => setState(() => _currentStep--),
              ),
            if (_currentStep < 2)
              CreatorLink(
                label: l10n.commonContinue,
                onPressed:
                    _isSaving ? null : () => setState(() => _currentStep++),
              ),
            CreatorButton(
              label: l10n.commonSave,
              icon: KubusGlyph.check,
              busy: _isSaving,
              onPressed: _isSaving || !canEdit ? null : _save,
            ),
          ],
        ),
      ],
    );
  }

  Future<void> _load() async {
    final provider = context.read<ArtworkProvider>();
    final collabProvider = AppConfig.isFeatureEnabled('collabInvites')
        ? context.read<CollabProvider>()
        : null;
    final id = widget.artworkId.trim();
    final run = ++_loadRun;
    _loadedFor = _viewer;
    var failed = false;
    var gone = false;
    var denied = false;
    if (mounted) {
      setState(() {
        _loading = true;
        _loadFailed = false;
        _recordGone = false;
        _permissionDenied = false;
      });
    }
    if (id.isEmpty) {
      if (mounted) {
        setState(() {
          _loading = false;
          _recordGone = true;
        });
      }
      return;
    }

    try {
      var artwork = await provider.fetchArtworkIfNeeded(id);
      if (artwork == null) {
        gone = true;
        return;
      }
      if (!artwork.isPublic && !artwork.mediaPreviewProvided) {
        final refreshed = await provider.refreshArtworkDetailMetadata(id);
        if (provider.detailRefreshFoundNotFound(id)) {
          gone = true;
          return;
        }
        if (refreshed == null) {
          failed = true;
          return;
        }
        // The fresh record also says whose work it is.
        artwork = refreshed;
      }
      if (!mounted || run != _loadRun) return;
      if (collabProvider != null) {
        final viewerWallet = WalletUtils.canonical(
          context.read<ProfileProvider>().currentUser?.walletAddress,
        );
        final viewerOwnsArtwork = artwork.viewerIsOwner == true ||
            (viewerWallet.isNotEmpty &&
                WalletUtils.equals(viewerWallet, artwork.walletAddress));
        if (!viewerOwnsArtwork) {
          try {
            await collabProvider.loadCollaborators(
              'artwork',
              id,
              refresh: true,
              showLoadingIndicator: false,
            );
          } catch (error) {
            if (isEntityNotFoundError(error)) {
              gone = true;
            } else if (isEntityForbiddenError(error) ||
                (mounted && !context.read<ProfileProvider>().isSignedIn)) {
              // A visitor without an account never edits: no Retry helps.
              denied = true;
            } else {
              failed = true;
            }
            return;
          }
        }
      }
      if (!mounted || run != _loadRun) return;
      final role = _resolveCurrentCollabRole(artwork);
      if (!_canEditArtwork(role)) {
        denied = true;
        return;
      }
    } catch (error) {
      if (isEntityNotFoundError(error)) {
        gone = true;
      } else if (isEntityForbiddenError(error)) {
        denied = true;
      } else {
        failed = true;
      }
    } finally {
      if (mounted && run == _loadRun) {
        setState(() {
          _loading = false;
          _loadFailed = failed;
          _recordGone = gone;
          _permissionDenied = denied;
        });
        if (!failed && !gone && !denied) _seedFromArtworkIfReady();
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
    // An artwork without a recorded place carries 0, 0: that is no place.
    final place = _recordedPlace(artwork);
    _latitudeController.text = place?.latitude.toString() ?? '';
    _longitudeController.text = place?.longitude.toString() ?? '';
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
      _saveAccepted = false;
      _problem = null;
    });
  }

  double? _parseNumber(String value) =>
      double.tryParse(value.trim().replaceAll(',', '.'));

  static LatLng? _recordedPlace(Artwork artwork) =>
      artwork.hasValidLocation ? artwork.position : null;

  void _changed() {
    setState(() {
      _saveAccepted = false;
      _problem = null;
    });
  }

  bool _hasUnsavedChanges(Artwork? artwork) {
    // Before the record filled the fields there is nothing anyone typed.
    if (!_seeded || _saveAccepted || artwork == null) return false;
    final oldLocationName = (artwork.metadata?['locationName'] ??
            artwork.metadata?['location_name'] ??
            '')
        .toString()
        .trim();
    final lat = _parseNumber(_latitudeController.text);
    final lng = _parseNumber(_longitudeController.text);
    final price = _priceController.text.trim().isEmpty
        ? null
        : _parseNumber(_priceController.text);
    final arFieldsEnabled = AppConfig.enableARViewer && _arEnabled;
    final scale = !arFieldsEnabled || _arScaleController.text.trim().isEmpty
        ? artwork.arScale
        : _parseNumber(_arScaleController.text);
    final invalidPrice =
        _priceController.text.trim().isNotEmpty && price == null;
    final invalidScale = arFieldsEnabled &&
        _arScaleController.text.trim().isNotEmpty &&
        scale == null;
    final tags = _tagsController.text
        .split(',')
        .map((tag) => tag.trim())
        .where((tag) => tag.isNotEmpty)
        .toList(growable: false);
    // Words that are no number read as nothing, like an empty field.
    final invalidPlace =
        (_latitudeController.text.trim().isNotEmpty && lat == null) ||
            (_longitudeController.text.trim().isNotEmpty && lng == null);
    return invalidPlace ||
        _nextCoverBytes != null ||
        (arFieldsEnabled && _nextModelBytes != null) ||
        _titleController.text.trim() != artwork.title ||
        _artistController.text.trim() != _seededArtistText.trim() ||
        _authoredBySelf != _initialAuthoredBySelf ||
        _descriptionController.text.trim() != artwork.description ||
        _categoryController.text.trim() != artwork.category ||
        !listEquals(tags, artwork.tags) ||
        _locationNameController.text.trim() != oldLocationName ||
        lat != _recordedPlace(artwork)?.latitude ||
        lng != _recordedPlace(artwork)?.longitude ||
        invalidPrice ||
        invalidScale ||
        price != artwork.price ||
        scale != artwork.arScale ||
        (AppConfig.enableARViewer && _arEnabled != artwork.arEnabled);
  }

  void _pickPoint(LatLng point) {
    setState(() {
      _latitudeController.text = point.latitude.toString();
      _longitudeController.text = point.longitude.toString();
      _saveAccepted = false;
      _problem = null;
    });
  }

  Future<void> _pickCover() async {
    final l10n = AppLocalizations.of(context)!;
    final change = _identityChanges;
    try {
      final result = await FilePicker.platform.pickFiles(
        type: FileType.image,
        withData: true,
      );
      final file = (result != null && result.files.isNotEmpty)
          ? result.files.first
          : null;
      final bytes = file?.bytes;
      if (!mounted || change != _identityChanges) return;
      if (file == null || bytes == null) return;
      setState(() {
        _nextCoverBytes = Uint8List.fromList(bytes);
        _nextCoverName = file.name;
      });
    } catch (_) {
      if (!mounted || change != _identityChanges) return;
      ScaffoldMessenger.of(context).showKubusSnackBar(
        SnackBar(content: Text(l10n.commonActionFailedToast)),
      );
    }
  }

  Future<void> _pickModel() async {
    final l10n = AppLocalizations.of(context)!;
    final change = _identityChanges;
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
      if (!mounted || change != _identityChanges) return;
      if (file == null || bytes == null) return;
      setState(() {
        _nextModelBytes = Uint8List.fromList(bytes);
        _nextModelName = file.name;
      });
    } catch (_) {
      if (!mounted || change != _identityChanges) return;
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

  /// Says what cannot be saved, on the step where it stands.
  void _refuse(int step, String sentence) {
    setState(() {
      _currentStep = step;
      _problem = sentence;
      _reveal++;
    });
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
      _refuse(0, l10n.artworkDraftTitleDescriptionRequired);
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

    final lat = _parseNumber(_latitudeController.text);
    final lng = _parseNumber(_longitudeController.text);
    final latRaw = _latitudeController.text.trim();
    final lngRaw = _longitudeController.text.trim();
    final place = _recordedPlace(artwork);
    // A recorded place can be moved, not emptied: say so instead of ignoring it.
    if ((latRaw.isNotEmpty || lngRaw.isNotEmpty || place != null) &&
        (lat == null || lng == null || lat.abs() > 90 || lng.abs() > 180)) {
      _refuse(1, l10n.artistCreatorInvalidCoordinatesToast);
      return;
    }
    if (lat != null && lng != null) {
      if (lat != place?.latitude) updates['latitude'] = lat;
      if (lng != place?.longitude) updates['longitude'] = lng;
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
    final nextPrice = nextPriceRaw.isEmpty ? null : _parseNumber(nextPriceRaw);
    if (nextPriceRaw.isNotEmpty && nextPrice == null) {
      _refuse(2, l10n.eventCreatorPriceInvalid);
      return;
    }
    if (nextPrice != artwork.price) {
      updates['price'] = nextPrice;
    }

    if (AppConfig.enableARViewer) {
      if (_arEnabled) {
        final nextArScaleRaw = _arScaleController.text.trim();
        final nextArScale =
            nextArScaleRaw.isEmpty ? null : _parseNumber(nextArScaleRaw);
        if (nextArScaleRaw.isNotEmpty && nextArScale == null) {
          _refuse(2, l10n.artworkEditScaleInvalid);
          return;
        }
        if (nextArScale != artwork.arScale) {
          updates['arScale'] = nextArScale;
        }
      }

      if (_arEnabled != artwork.arEnabled) {
        updates['isAREnabled'] = _arEnabled;
      }
    }

    final hasUploads = _nextCoverBytes != null ||
        (AppConfig.enableARViewer && _arEnabled && _nextModelBytes != null);
    if (updates.isEmpty && !hasUploads) {
      messenger.showKubusSnackBar(
        SnackBar(content: Text(l10n.artworkEditNoChanges)),
      );
      return;
    }

    setState(() {
      _isSaving = true;
      _problem = null;
      _saveAccepted = false;
    });

    // An upload can outlast the account that started it. What it returns is
    // then never written with another account's session.
    final api = BackendApiService();
    final account = api.authAccountKey;
    bool accountLeft() =>
        account.isNotEmpty && !api.isSessionOfAccount(account);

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
        // The second file is not sent with another account's session either.
        if (accountLeft()) return;
      }

      if (AppConfig.enableARViewer && _arEnabled && _nextModelBytes != null) {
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

      if (accountLeft()) return;
      final result = await provider.saveArtwork(widget.artworkId, updates);
      if (accountLeft()) return;

      if (result.status == ArtworkUpdateStatus.alreadyInFlight) {
        // The first request is still running and will report for itself.
        return;
      }

      if (!result.succeeded) {
        // The write did not happen: say so, keep the editor and every field
        // the user typed, and do not leave.
        final message = _failureMessage(l10n, result.failure, result.hold);
        if (mounted) {
          setState(() {
            _problem = message;
            _reveal++;
          });
        } else {
          // The page is gone: the message follows the person.
          messenger.showKubusSnackBar(SnackBar(content: Text(message)));
        }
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
      setState(() {
        _saveAccepted = true;
        _nextCoverBytes = null;
        _nextCoverName = null;
        _nextModelBytes = null;
        _nextModelName = null;
        _isSaving = false;
      });
      _closeEditor(shellScope: shellScope, navigator: navigator);
    } catch (error) {
      if (accountLeft()) return;
      final message = _failureMessage(
        l10n,
        classifyArtworkUpdateFailure(error),
        error is ArtworkEditorialHoldException ? error : null,
      );
      if (!mounted) {
        messenger.showKubusSnackBar(SnackBar(content: Text(message)));
        return;
      }
      setState(() {
        _problem = message;
        _reveal++;
      });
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
        return l10n.artworkEditSaveFailed;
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

  Future<void> _leaveWorkspace(
      Artwork art, DesktopShellScope? shellScope) async {
    if (_isSaving) {
      ScaffoldMessenger.of(context).showKubusSnackBar(
        SnackBar(
          content: Text(AppLocalizations.of(context)!.creatorStillSaving),
        ),
      );
      return;
    }
    if (_hasUnsavedChanges(art) &&
        !await CreatorUnsavedGuard.askToLeave(context)) {
      return;
    }
    if (mounted) shellScope?.popScreen();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final provider = context.watch<ArtworkProvider>();
    final profileProvider = context.watch<ProfileProvider>();
    final selfName = AuthoredBySelf.displayNameFor(
      profileProvider.currentUser,
    );
    if (AppConfig.isFeatureEnabled('collabInvites')) {
      context.watch<CollabProvider>();
    }
    final artwork = provider.getArtworkById(widget.artworkId);
    final shellScope = DesktopShellScope.of(context);
    final steps = [
      CreatorStep(
          l10n.artworkCreatorStepBasics, l10n.artworkCreatorStepBasicsHint),
      CreatorStep(
          l10n.artworkCreatorStepPlace, l10n.artworkCreatorStepPlaceHint),
      CreatorStep(
          l10n.artworkCreatorReview, l10n.artworkCreatorStepPublishHint),
    ];

    Widget stateContent;
    if (_loading) {
      stateContent = const KubusPageLoading.reading();
    } else if (_loadFailed) {
      stateContent = HomeMessage(
        l10n.commonDidNotLoad,
        retry: () => unawaited(_load()),
      );
    } else if (_recordGone || artwork == null) {
      stateContent = PublicEntityNotFoundBody(
        sentence: l10n.publicEntityGoneReason,
        showBack: widget.chrome == ArtworkEditChrome.standalone,
      );
    } else {
      stateContent = const SizedBox.shrink();
    }

    final frame = CreatorFrame(
      title: l10n.commonEdit,
      steps: const [],
      current: 0,
      hosted: widget.chrome != ArtworkEditChrome.standalone,
      reveal: _reveal,
      onStep: (_) {},
      onBack: () {
        if (widget.chrome == ArtworkEditChrome.workspace &&
            shellScope != null) {
          shellScope.popScreen();
        } else if (widget.chrome != ArtworkEditChrome.bodyOnly) {
          Navigator.of(context).maybePop();
        }
      },
      closeLabel: l10n.commonClose,
      children: [stateContent],
    );
    final sharedState = _recordGone ||
        _permissionDenied ||
        (artwork == null && !_loading && !_loadFailed);
    if (_permissionDenied) {
      stateContent = CreatorNoAccess(
          hosted: widget.chrome != ArtworkEditChrome.standalone);
    }

    final guarded = CreatorUnsavedGuard(
      dirty: _hasUnsavedChanges(artwork),
      busy: _isSaving,
      child: sharedState
          ? Scaffold(
              backgroundColor: KubusFamilyColors.of(context).ground,
              body: SafeArea(child: stateContent),
            )
          : artwork == null || _loading || _loadFailed
              ? frame
              : Form(
                  key: _formKey,
                  child: CreatorFrame(
                    title: l10n.commonEdit,
                    steps: steps,
                    current: _currentStep,
                    hosted: widget.chrome != ArtworkEditChrome.standalone,
                    reveal: _reveal,
                    onStep: (next) {
                      if (!_isSaving) setState(() => _currentStep = next);
                    },
                    onBack: () {
                      if (_currentStep > 0 && !_isSaving) {
                        setState(() => _currentStep--);
                        return;
                      }
                      if (widget.chrome == ArtworkEditChrome.workspace &&
                          shellScope != null) {
                        unawaited(_leaveWorkspace(artwork, shellScope));
                      } else if (widget.chrome != ArtworkEditChrome.bodyOnly) {
                        Navigator.of(context).maybePop();
                      }
                    },
                    closeLabel: l10n.commonClose,
                    aside: _aside(l10n, artwork),
                    footer: _footer(l10n, artwork),
                    children: switch (_currentStep) {
                      0 => [_basics(l10n, artwork, selfName)],
                      1 => [_place(l10n)],
                      _ => [_review(l10n)],
                    },
                  ),
                ),
    );
    return guarded;
  }
}
