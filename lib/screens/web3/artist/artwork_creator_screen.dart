import 'dart:async';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:latlong2/latlong.dart';
import 'package:provider/provider.dart';

import '../../../config/config.dart';
import '../../../l10n/app_localizations.dart';
import '../../../models/artwork.dart';
import '../../../models/collectible.dart';
import '../../../providers/app_refresh_provider.dart';
import '../../../providers/artwork_drafts_provider.dart';
import '../../../services/account_identity.dart';
import '../../../providers/collab_provider.dart';
import '../../../providers/profile_provider.dart';
import '../../../providers/wallet_provider.dart';
import '../../../providers/web3provider.dart';
import '../../../services/nft_minting_service.dart';
import '../../../utils/artwork_navigation.dart';
import '../../../utils/authored_by_self.dart';
import '../../../utils/kubus_family_tokens.dart';
import '../../../utils/wallet_utils.dart';
import '../../../widgets/authored_by_self_toggle.dart';
import '../../../widgets/collaboration_panel.dart';
import '../../../widgets/common/kubus_family_brand.dart';
import '../../../widgets/common/kubus_icon.dart';
import '../../../widgets/common/kubus_meter_bar.dart';
import '../../../widgets/creator/flat/creator_fields.dart';
import '../../../widgets/creator/flat/creator_frame.dart';
import '../../../widgets/creator/flat/creator_list_row.dart';
import '../../../widgets/creator/flat/creator_place_map.dart';
import '../../../widgets/creator/flat/unsaved_guard.dart';
import '../../../widgets/draft_collaboration_invite_panel.dart';
import '../../../widgets/glass_components.dart';
import '../../../widgets/inline_loading.dart';
import '../../../widgets/kubus_snackbar.dart';
import '../../../widgets/navigation/kubus_island.dart';
import '../../desktop/desktop_shell.dart';
import '../../../widgets/common/settings_check.dart';
import 'artwork_ar_manager_screen.dart';

class ArtworkCreatorScreen extends StatefulWidget implements KubusIslandAware {
  final String draftId;
  final VoidCallback? onCreated;
  final bool forceDraftOnly;

  const ArtworkCreatorScreen({
    super.key,
    required this.draftId,
    this.onCreated,
    this.forceDraftOnly = false,
  });

  @override
  State<ArtworkCreatorScreen> createState() => _ArtworkCreatorScreenState();
}

class _ArtworkCreatorScreenState extends State<ArtworkCreatorScreen> {
  final _formKey = GlobalKey<FormState>();

  late final TextEditingController _titleController;
  late final TextEditingController _artistController;
  late final TextEditingController _descriptionController;
  late final TextEditingController _tagsController;
  late final TextEditingController _latController;
  late final TextEditingController _lngController;
  late final TextEditingController _locationNameController;
  late final TextEditingController _poapEventIdController;
  late final TextEditingController _poapClaimUrlController;
  late final TextEditingController _poapRewardAmountController;
  late final TextEditingController _poapTitleController;
  late final TextEditingController _poapDescriptionController;
  late final TextEditingController _poapClaimDaysController;
  late final TextEditingController _nftSeriesNameController;
  late final TextEditingController _nftSeriesDescriptionController;
  late final TextEditingController _nftSupplyController;
  late final TextEditingController _nftMintPriceController;
  late final TextEditingController _nftRoyaltyController;

  LatLng _location = LatLng(0, 0);
  bool _didInitFromDraft = false;
  Route<dynamic>? _creatorRoute;
  bool _missingRouteDismissScheduled = false;
  bool _creatorRouteLeaving = false;

  ArtworkPoapMode? _lastFeeMode;
  Future<Map<String, dynamic>?>? _feeFuture;

  /// Why the last Next or Publish did not go through.
  String? _problem;

  /// Counted up with each problem, so the foot comes into view.
  int _reveal = 0;

  /// Publish was pressed without a cover; said beside the cover itself.
  bool _needsCover = false;
  bool _inviting = false;

  /// The attendance choice that counts in this build: a rewarded badge needs
  /// web3, so a draft that asks for one goes on without a badge here.
  ArtworkPoapMode _attendanceMode(ArtworkDraftState draft) =>
      !AppConfig.web3Enabled && draft.poapMode == ArtworkPoapMode.kubusPoap
          ? ArtworkPoapMode.none
          : draft.poapMode;

  @override
  void initState() {
    super.initState();
    _titleController = TextEditingController();
    _artistController = TextEditingController();
    _descriptionController = TextEditingController();
    _tagsController = TextEditingController();
    _latController = TextEditingController();
    _lngController = TextEditingController();
    _locationNameController = TextEditingController();
    _poapEventIdController = TextEditingController();
    _poapClaimUrlController = TextEditingController();
    _poapRewardAmountController = TextEditingController(text: '1');
    _poapTitleController = TextEditingController();
    _poapDescriptionController = TextEditingController();
    _poapClaimDaysController = TextEditingController(text: '7');
    _nftSeriesNameController = TextEditingController();
    _nftSeriesDescriptionController = TextEditingController();
    _nftSupplyController = TextEditingController(text: '100');
    _nftMintPriceController = TextEditingController(text: '50');
    _nftRoyaltyController = TextEditingController(text: '10');
  }

  @override
  void dispose() {
    _titleController.dispose();
    _artistController.dispose();
    _descriptionController.dispose();
    _tagsController.dispose();
    _latController.dispose();
    _lngController.dispose();
    _locationNameController.dispose();
    _poapEventIdController.dispose();
    _poapClaimUrlController.dispose();
    _poapRewardAmountController.dispose();
    _poapTitleController.dispose();
    _poapDescriptionController.dispose();
    _poapClaimDaysController.dispose();
    _nftSeriesNameController.dispose();
    _nftSeriesDescriptionController.dispose();
    _nftSupplyController.dispose();
    _nftMintPriceController.dispose();
    _nftRoyaltyController.dispose();
    super.dispose();
  }

  // ---------------------------------------------------------------------------
  // Helpers
  // ---------------------------------------------------------------------------

  /// A coordinate as typed, with a comma or a dot.
  static double? _coordinate(String text) =>
      double.tryParse(text.trim().replaceAll(',', '.'));

  bool _validateLatLng(double lat, double lng) =>
      lat >= -90 && lat <= 90 && lng >= -180 && lng <= 180;

  void _updateLocationFromFields(ArtworkDraftsProvider drafts) {
    final lat = _coordinate(_latController.text);
    final lng = _coordinate(_lngController.text);
    if (lat == null || lng == null) return;
    if (!_validateLatLng(lat, lng)) return;
    setState(() => _location = LatLng(lat, lng));
    drafts.updateLocation(
      draftId: widget.draftId,
      enabled: true,
      locationName: _locationNameController.text.trim().isEmpty
          ? null
          : _locationNameController.text.trim(),
      latitude: lat,
      longitude: lng,
    );
  }

  String _resolveWalletAddress(BuildContext context) {
    if (!AppConfig.web3Enabled || !AppConfig.allowsDestination('wallet')) {
      return '';
    }
    final profileProvider = context.read<ProfileProvider>();
    final walletProvider = context.read<WalletProvider?>();
    final web3Provider = context.read<Web3Provider?>();
    return WalletUtils.coalesce(
      walletAddress: profileProvider.currentUser?.walletAddress,
      wallet: walletProvider?.currentWalletAddress ??
          web3Provider?.walletAddress ??
          '',
    );
  }

  Future<ui.Image?> _decodeImage(Uint8List bytes) async {
    try {
      final codec = await ui.instantiateImageCodec(bytes);
      final frame = await codec.getNextFrame();
      return frame.image;
    } catch (_) {
      return null;
    }
  }

  void _applyDraftToControllers(ArtworkDraftState draft) {
    _titleController.text = draft.title;
    _artistController.text = draft.artistName;
    _descriptionController.text = draft.description;
    _tagsController.text = draft.tagsCsv;
    if (!draft.locationEnabled) {
      _locationNameController.text = '';
      _latController.text = '';
      _lngController.text = '';
    } else {
      _locationNameController.text = (draft.locationName ?? '').trim();
      final lat = draft.latitude;
      final lng = draft.longitude;
      if (lat != null && lng != null) {
        _latController.text = lat.toStringAsFixed(6);
        _lngController.text = lng.toStringAsFixed(6);
        _location = LatLng(lat, lng);
      }
    }
    _poapRewardAmountController.text = draft.poapRewardAmount.toString();
    _poapTitleController.text = draft.poapTitle;
    _poapDescriptionController.text = draft.poapDescription;
    _poapEventIdController.text = draft.poapEventId;
    _poapClaimUrlController.text = draft.poapClaimUrl;
    _poapClaimDaysController.text = draft.poapClaimDurationDays.toString();
    _nftSeriesNameController.text = draft.nftSeriesName;
    _nftSeriesDescriptionController.text = draft.nftSeriesDescription;
    _nftSupplyController.text = draft.nftTotalSupply.toString();
    _nftMintPriceController.text = draft.nftMintPrice.toStringAsFixed(0);
    _nftRoyaltyController.text = draft.nftRoyaltyPercent.toStringAsFixed(0);
  }

  void _updateFeeEstimateIfNeeded(
    ArtworkDraftsProvider drafts,
    ArtworkDraftState draft,
  ) {
    final mode = _attendanceMode(draft);
    if (mode == ArtworkPoapMode.none) {
      _feeFuture = null;
      _lastFeeMode = mode;
      return;
    }
    if (_lastFeeMode == mode && _feeFuture != null) return;
    _lastFeeMode = mode;
    _feeFuture = drafts.estimatePoapFees(mode);
  }

  bool _isLocationEnabled(ArtworkDraftState draft) {
    if (draft.locationEnabled) return true;
    if (draft.latitude != null || draft.longitude != null) return true;
    if ((draft.locationName ?? '').trim().isNotEmpty) return true;
    return false;
  }

  // ---------------------------------------------------------------------------
  // File pickers
  // ---------------------------------------------------------------------------

  Future<void> _pickCover(ArtworkDraftsProvider drafts) async {
    final messenger = ScaffoldMessenger.of(context);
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
      messenger.showKubusSnackBar(
        SnackBar(content: Text(l10n.commonActionFailedToast)),
      );
      return;
    }

    final decoded = await _decodeImage(bytes);
    if (!mounted) return;
    if (decoded == null) {
      messenger.showKubusSnackBar(
        SnackBar(content: Text(l10n.commonActionFailedToast)),
      );
      return;
    }

    final width = decoded.width;
    final height = decoded.height;
    final minSide = 512;
    if (width < minSide || height < minSide) {
      messenger.showKubusSnackBar(
        SnackBar(content: Text(l10n.artworkCreatorCoverTooSmall)),
      );
      return;
    }

    final ratio = width / height;
    if (ratio < 0.75 || ratio > 3.5) {
      messenger.showKubusSnackBar(
        SnackBar(content: Text(l10n.artworkCreatorCoverRatio)),
      );
      return;
    }

    drafts.setCover(
      draftId: widget.draftId,
      bytes: bytes,
      fileName: file.name.trim().isEmpty ? 'cover.png' : file.name,
      width: width,
      height: height,
    );
  }

  Future<void> _pickPoapImage(ArtworkDraftsProvider drafts) async {
    final messenger = ScaffoldMessenger.of(context);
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
      messenger.showKubusSnackBar(
        SnackBar(content: Text(l10n.commonActionFailedToast)),
      );
      return;
    }

    final decoded = await _decodeImage(bytes);
    if (!mounted) return;
    if (decoded == null) {
      messenger.showKubusSnackBar(
        SnackBar(content: Text(l10n.commonActionFailedToast)),
      );
      return;
    }

    final width = decoded.width;
    final height = decoded.height;
    const minSide = 256;
    if (width < minSide || height < minSide) {
      messenger.showKubusSnackBar(
        SnackBar(content: Text(l10n.artworkCreatorAttendanceImageTooSmall)),
      );
      return;
    }

    drafts.setPoapImage(
      draftId: widget.draftId,
      bytes: bytes,
      fileName: file.name.trim().isEmpty ? 'badge.png' : file.name,
      width: width,
      height: height,
    );
  }

  Future<void> _pickGallery(ArtworkDraftsProvider drafts) async {
    final messenger = ScaffoldMessenger.of(context);
    final l10n = AppLocalizations.of(context)!;

    final picked = await FilePicker.platform.pickFiles(
      type: FileType.image,
      withData: true,
      allowMultiple: true,
    );
    final files = picked?.files ?? const <PlatformFile>[];
    if (!mounted) return;
    if (files.isEmpty) return;

    final items = <ArtworkDraftGalleryItem>[];
    for (final file in files) {
      final bytes = file.bytes;
      if (bytes == null || bytes.isEmpty) continue;
      final decoded = await _decodeImage(bytes);
      if (!mounted) return;
      items.add(
        ArtworkDraftGalleryItem(
          bytes: bytes,
          fileName: file.name.trim().isEmpty ? 'gallery.png' : file.name,
          width: decoded?.width,
          height: decoded?.height,
          sizeBytes: file.size,
        ),
      );
    }

    if (items.isEmpty) {
      messenger.showKubusSnackBar(
        SnackBar(content: Text(l10n.commonActionFailedToast)),
      );
      return;
    }

    drafts.addGalleryItems(widget.draftId, items);
  }

  // ---------------------------------------------------------------------------
  // Steps and publishing
  // ---------------------------------------------------------------------------

  void _say(String problem) => setState(() {
        _problem = problem;
        _reveal++;
      });

  void _goTo(ArtworkDraftsProvider drafts, int step) {
    setState(() => _problem = null);
    drafts.setStep(widget.draftId, step);
  }

  void _next(ArtworkDraftsProvider drafts, ArtworkDraftState draft) {
    if (!_formKey.currentState!.validate()) return;
    if (draft.currentStep == 1) {
      final problem = _validateLocation(drafts: drafts, draft: draft);
      if (problem != null) {
        _say(problem);
        return;
      }
    }
    _goTo(drafts, draft.currentStep + 1);
  }

  /// Saves the typed coordinates into the draft, or says why they cannot be.
  String? _validateLocation({
    required ArtworkDraftsProvider drafts,
    required ArtworkDraftState draft,
  }) {
    final l10n = AppLocalizations.of(context)!;
    final latText = _latController.text.trim();
    final lngText = _lngController.text.trim();
    final nameText = _locationNameController.text.trim();

    if (!_isLocationEnabled(draft) ||
        (latText.isEmpty && lngText.isEmpty && nameText.isEmpty)) {
      drafts.updateLocation(draftId: widget.draftId, enabled: false);
      return null;
    }
    if (latText.isEmpty || lngText.isEmpty) {
      return l10n.artworkDraftCoordinatesRequired;
    }
    final lat = _coordinate(latText);
    final lng = _coordinate(lngText);
    if (lat == null || lng == null || !_validateLatLng(lat, lng)) {
      return l10n.artworkDraftCoordinatesInvalid;
    }
    drafts.updateLocation(
      draftId: widget.draftId,
      enabled: true,
      locationName: nameText.isEmpty ? null : nameText,
      latitude: lat,
      longitude: lng,
    );
    _location = LatLng(lat, lng);
    return null;
  }

  Future<void> _publishDraft(ArtworkDraftsProvider drafts) async {
    final l10n = AppLocalizations.of(context)!;
    final messenger = ScaffoldMessenger.of(context);

    final draft = drafts.getDraft(widget.draftId);
    if (draft == null) return;
    if (draft.isSubmitting || draft.createdArtwork != null) return;
    drafts.clearSubmitError(widget.draftId);
    setState(() => _problem = null);

    if (draft.title.trim().isEmpty || draft.description.trim().isEmpty) {
      _goTo(drafts, 0);
      // The fields say what is missing once they are on screen again.
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _formKey.currentState?.validate();
      });
      return;
    }
    if (draft.coverBytes == null) {
      _needsCover = true;
      _goTo(drafts, 0);
      return;
    }
    final location = _validateLocation(drafts: drafts, draft: draft);
    if (location != null) {
      _goTo(drafts, 1);
      _say(location);
      return;
    }

    // A wallet is optional: any signed-in account publishes under its session
    // (the backend checks the creator capability). Only a guest is stopped.
    final wallet = _resolveWalletAddress(context);
    final profileProvider = context.read<ProfileProvider>();
    if (wallet.isEmpty && profileProvider.isGuest) {
      _say(l10n.artworkCreatorSignInToPublish);
      return;
    }
    if (!profileProvider.isSignedIn && !profileProvider.isGuest) {
      // The account's name is not known yet, and with it the tick "I made
      // this" would be lost (N354).
      if (profileProvider.isAccountUnread) {
        profileProvider.readAccountAgain();
        _say(l10n.commonOffline);
      } else {
        _say(l10n.commonLoading);
      }
      return;
    }
    setState(() => _problem = null);

    // A stale tick (signed out or name removed since) must not be sent.
    if (draft.authoredBySelf &&
        AuthoredBySelf.displayNameFor(profileProvider.currentUser) == null) {
      drafts.updateBasics(draftId: widget.draftId, authoredBySelf: false);
    }

    final accountEpoch = AccountIdentity.accountEpoch;
    final created = await drafts.submitDraft(
      draftId: widget.draftId,
      walletAddress: wallet,
      l10n: l10n,
    );
    // A failure stands on the page, in draft.submitError; nothing is cleared.
    if (!mounted) return;
    if (AccountIdentity.accountEpoch != accountEpoch ||
        !identical(drafts.getDraft(widget.draftId), draft)) {
      return;
    }
    if (created == null) {
      setState(() => _reveal++);
      return;
    }

    final inviteResult = await _dispatchDraftCollaborationInvites(
      l10n: l10n,
      drafts: drafts,
      draft: draft,
      artworkId: created.id,
      accountEpoch: accountEpoch,
    );
    if (!mounted ||
        AccountIdentity.accountEpoch != accountEpoch ||
        !identical(drafts.getDraft(widget.draftId), draft)) {
      return;
    }

    try {
      context.read<AppRefreshProvider>().triggerPortfolio();
    } catch (_) {}

    if (inviteResult != null) {
      messenger.showKubusSnackBar(SnackBar(content: Text(inviteResult)));
    }
  }

  Future<String?> _dispatchDraftCollaborationInvites({
    required AppLocalizations l10n,
    required ArtworkDraftsProvider drafts,
    required ArtworkDraftState draft,
    required String artworkId,
    required int accountEpoch,
  }) async {
    if (!AppConfig.isFeatureEnabled('collabInvites')) return null;
    // Leaving the page stops nothing: every invitation still goes out. Only another
    // account does.
    bool accountIsCurrent() => AccountIdentity.accountEpoch == accountEpoch;
    if (!accountIsCurrent()) return null;
    final pending = List<DraftCollaborationInvite>.from(
      draft.collaborationInvites,
      growable: false,
    );
    if (pending.isEmpty) return null;

    final collab = context.read<CollabProvider>();
    var sent = 0;
    var sentByAddress = 0;
    var failed = 0;
    for (final invite in pending) {
      if (!accountIsCurrent()) return null;
      try {
        await collab.inviteCollaborator(
          entityType: 'artwork',
          entityId: artworkId,
          invitedIdentifier: invite.invitedIdentifier,
          role: invite.role,
        );
        if (!accountIsCurrent()) return null;
        invite.invitedIdentifier.contains('@') ? sentByAddress++ : sent++;
      } catch (_) {
        if (!accountIsCurrent()) return null;
        failed++;
      }
    }

    if (accountIsCurrent() &&
        identical(drafts.getDraft(widget.draftId), draft) &&
        sent + sentByAddress > 0) {
      drafts.clearDraftCollaborationInvites(widget.draftId);
      unawaited(collab.refreshCollaboratorsInBackground('artwork', artworkId));
    }

    return <String>[
      if (sent > 0 && failed > 0)
        l10n.artworkCreatorInvitePartialResult(sent, failed)
      else if (sent > 0)
        sent == 1
            ? l10n.artworkCreatorInviteSentSingular
            : l10n.artworkCreatorInviteSentPlural(sent)
      else if (failed > 0)
        failed == 1
            ? l10n.artworkCreatorInviteFailedSingular
            : l10n.artworkCreatorInviteFailedPlural(failed),
      if (sentByAddress > 0) l10n.collabInviteByAddressSent(sentByAddress),
    ].join(' ');
  }

  Future<void> _mintNftForCreated({required ArtworkDraftState draft}) async {
    if (!AppConfig.web3Enabled) return;
    final l10n = AppLocalizations.of(context)!;
    final messenger = ScaffoldMessenger.of(context);
    final scheme = Theme.of(context).colorScheme;
    final wallet = _resolveWalletAddress(context);
    final artwork = context
        .read<ArtworkDraftsProvider>()
        .getDraft(widget.draftId)
        ?.createdArtwork;
    if (artwork == null) return;

    if (wallet.isEmpty) {
      messenger.showKubusSnackBar(
        SnackBar(content: Text(l10n.walletActionConnectWalletRequiredToast)),
      );
      return;
    }

    final seriesName = draft.nftSeriesName.trim().isNotEmpty
        ? draft.nftSeriesName.trim()
        : (draft.title.trim().isNotEmpty ? draft.title.trim() : artwork.title);
    final seriesDescription = draft.nftSeriesDescription.trim().isNotEmpty
        ? draft.nftSeriesDescription.trim()
        : (draft.description.trim().isNotEmpty
            ? draft.description.trim()
            : artwork.description);

    final supply = draft.nftTotalSupply < 1 ? 1 : draft.nftTotalSupply;
    final double mintPrice = draft.nftMintPrice < 0 ? 0.0 : draft.nftMintPrice;
    final royalty = draft.nftRoyaltyPercent.clamp(0, 100).toDouble();

    final closeProgress = showKubusProgressDialog(
      context: context,
      builder: (context) => KubusAlertDialog(
        size: KubusDialogSize.compact,
        backgroundColor: scheme.surface,
        title: Text(l10n.pushArchiveObjectCreatingTitle),
        content: Row(
          children: [
            const SizedBox(
              width: 18,
              height: 18,
              child: InlineLoading(tileSize: 3.5),
            ),
            const SizedBox(width: KubusSpace.s13),
            Expanded(child: Text(l10n.archiveObjectCreationPleaseWait)),
          ],
        ),
      ),
    );

    try {
      final result = await NFTMintingService().mintNFT(
        artworkId: artwork.id,
        artworkTitle: artwork.title,
        artistName: artwork.artist,
        ownerAddress: wallet,
        imageUrl: artwork.imageUrl,
        model3DURL: artwork.model3DURL,
        metadata: artwork.metadata,
        seriesName: seriesName,
        seriesDescription: seriesDescription,
        totalSupply: supply,
        rarity: CollectibleRarity.rare,
        type: CollectibleType.nft,
        mintPrice: mintPrice,
        royaltyPercentage: royalty,
        requiresARInteraction: artwork.arEnabled,
      );

      closeProgress();
      if (!mounted) return;

      if (result.success) {
        messenger.showKubusSnackBar(
          SnackBar(content: Text(l10n.archiveObjectCreatedToast)),
        );
      } else {
        messenger.showKubusSnackBar(
          SnackBar(
            content: Text(l10n.archiveObjectCreateFailed),
          ),
        );
      }
    } catch (_) {
      closeProgress();
      if (!mounted) return;
      messenger.showKubusSnackBar(
        SnackBar(content: Text(l10n.archiveObjectCreateFailed)),
      );
    }
  }

  Future<void> _openArManager(String artworkId) async {
    if (artworkId.isEmpty) return;
    await Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => ArtworkArManagerScreen(artworkId: artworkId),
      ),
    );
  }

  void _done(ArtworkDraftsProvider drafts, Artwork created) {
    if (widget.onCreated != null) {
      widget.onCreated!.call();
      return;
    }
    _creatorRouteLeaving = true;
    final shellScope = DesktopShellScope.of(context);
    if (shellScope != null) {
      shellScope.popScreen();
    } else {
      Navigator.of(context).maybePop(created.id);
    }
    drafts.disposeDraft(widget.draftId);
  }

  // ---------------------------------------------------------------------------
  // Step 1: basics
  // ---------------------------------------------------------------------------

  Widget _cover(ArtworkDraftsProvider drafts, ArtworkDraftState draft) {
    final l10n = AppLocalizations.of(context)!;
    final busy = draft.isSubmitting;
    final bytes = draft.coverBytes;
    final pick = busy ? null : () => unawaited(_pickCover(drafts));
    // The default drawings of a work, taken in turn by the chosen kind.
    final kind = _kinds(l10n).indexWhere((k) => k.$1 == draft.category);
    final drawing = (kind < 0 ? 0 : kind % 3) + 1;
    return LayoutBuilder(
      builder: (context, constraints) {
        final picture = Semantics(
          button: true,
          image: bytes != null,
          label: bytes == null
              ? l10n.introProfileAddPhoto
              : l10n.artworkCreatorChangeCover,
          child: InkWell(
            key: const Key('creator_cover'),
            onTap: pick,
            child: AspectRatio(
              aspectRatio: 4 / 5,
              child: ClipRect(
                child: bytes == null
                    ? SvgPicture.asset(
                        'assets/programme_covers/artwork-$drawing-gallery-'
                        '${Theme.of(context).brightness == Brightness.dark ? 'dark' : 'light'}.svg',
                        excludeFromSemantics: true,
                        fit: BoxFit.cover,
                      )
                    : Image.memory(bytes, fit: BoxFit.cover),
              ),
            ),
          ),
        );
        return SizedBox(
          width: constraints.maxWidth,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              picture,
              const SizedBox(height: KubusSpace.s13),
              Wrap(
                spacing: KubusSpace.s21,
                runSpacing: KubusSpace.s8,
                children: [
                  CreatorLink(
                    isInkAction: true,
                    label: bytes == null
                        ? l10n.introProfileAddPhoto
                        : l10n.artworkCreatorChangeCover,
                    semanticLabel:
                        bytes == null ? null : l10n.artworkCreatorChangeCover,
                    icon: KubusGlyph.camera,
                    onPressed: pick,
                  ),
                  CreatorLink(
                    isInkAction: true,
                    label: l10n.artworkCreatorMorePhotos,
                    icon: KubusGlyph.add,
                    onPressed:
                        busy ? null : () => unawaited(_pickGallery(drafts)),
                  ),
                  if (bytes != null)
                    CreatorLink(
                      isInkAction: true,
                      label: l10n.commonRemove,
                      icon: KubusGlyph.trash,
                      onPressed:
                          busy ? null : () => drafts.clearCover(widget.draftId),
                    ),
                ],
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _galleryRow(
    ArtworkDraftsProvider drafts,
    ArtworkDraftState draft,
    int index,
  ) {
    final l10n = AppLocalizations.of(context)!;
    final item = draft.gallery[index];
    final busy = draft.isSubmitting;
    Widget button(String tip, KubusIcon icon, VoidCallback? onPressed) =>
        IconButton(tooltip: tip, onPressed: onPressed, icon: icon);
    return CreatorListRow(
      title: item.fileName,
      thumb: Image.memory(item.bytes, fit: BoxFit.cover),
      trailing: [
        button(
          l10n.artworkCreatorMoveUp,
          const KubusIcon.arrow(AxisDirection.up),
          index == 0 || busy
              ? null
              : () => drafts.reorderGallery(widget.draftId, index, index - 1),
        ),
        button(
          l10n.artworkCreatorMoveDown,
          const KubusIcon.arrow(AxisDirection.down),
          index == draft.gallery.length - 1 || busy
              ? null
              : () => drafts.reorderGallery(widget.draftId, index, index + 2),
        ),
        button(
          l10n.commonRemove,
          const KubusIcon(KubusGlyph.trash),
          busy ? null : () => drafts.removeGalleryItem(widget.draftId, index),
        ),
      ],
    );
  }

  List<Widget> _basics(
    ArtworkDraftsProvider drafts,
    ArtworkDraftState draft,
  ) {
    final l10n = AppLocalizations.of(context)!;
    final profile = context.watch<ProfileProvider>();
    final selfName = AuthoredBySelf.displayNameFor(profile.currentUser);
    final selfActive = draft.authoredBySelf && selfName != null;
    return [
      _cover(drafts, draft),
      if (draft.coverBytes == null) ...[
        const SizedBox(height: KubusSpace.s8),
        Text(
          l10n.artworkCreatorCoverStandIn,
          style: KubusFamilyType.of(context).small,
        ),
      ],
      if (_needsCover && draft.coverBytes == null) ...[
        const SizedBox(height: KubusSpace.s13),
        CreatorProblem(l10n.artworkDraftCoverRequired),
      ],
      for (var i = 0; i < draft.gallery.length; i++)
        _galleryRow(drafts, draft, i),
      const SizedBox(height: KubusSpace.s34),
      CreatorTextBox(
        label: l10n.commonTitle,
        hint: l10n.artworkCreatorTitleHint,
        controller: _titleController,
        maxLength: 255,
        enabled: !draft.isSubmitting,
        onChanged: (v) =>
            drafts.updateBasics(draftId: widget.draftId, title: v),
        validator: (value) => (value ?? '').trim().isEmpty
            ? l10n.artworkCreatorTitleRequired
            : null,
      ),
      const SizedBox(height: KubusSpace.s21),
      // The author of the work: optional, never prefilled from the account.
      CreatorTextBox(
        label: l10n.artworkEditArtistLabel,
        helper: selfActive
            ? l10n.artworkAuthoredBySelfFieldHelper
            : l10n.artworkDraftArtistHelper,
        controller: _artistController,
        maxLength: 255,
        readOnly: selfActive,
        enabled: !draft.isSubmitting,
        textInputAction: TextInputAction.next,
        onChanged: (v) =>
            drafts.updateBasics(draftId: widget.draftId, artistName: v),
      ),
      AuthoredBySelfToggle(
        flat: true,
        value: selfActive,
        profileName: selfName,
        enabled: !draft.isSubmitting,
        onChanged: (next) {
          if (next && selfName == null) return;
          if (next) _artistController.text = selfName!;
          drafts.updateBasics(
            draftId: widget.draftId,
            authoredBySelf: next,
            artistName: next ? selfName : null,
          );
        },
      ),
      const SizedBox(height: KubusSpace.s21),
      CreatorTextBox(
        label: l10n.artworkCreatorAboutLabel,
        hint: l10n.artworkCreatorAboutHint,
        maxLines: 4,
        controller: _descriptionController,
        enabled: !draft.isSubmitting,
        onChanged: (v) =>
            drafts.updateBasics(draftId: widget.draftId, description: v),
        validator: (value) => (value ?? '').trim().isEmpty
            ? l10n.artworkCreatorAboutRequired
            : null,
      ),
    ];
  }

  /// Stored values stay as they are; only the words are translated.
  List<(String, String)> _kinds(AppLocalizations l10n) => [
        ('Digital Art', l10n.artworkCreatorKindDigital),
        ('Street Art', l10n.artworkCreatorKindStreet),
        ('Sculpture', l10n.artworkCreatorKindSculpture),
        ('Photography', l10n.artworkCreatorKindPhotography),
        ('General', l10n.artworkCreatorKindGeneral),
      ];

  Widget _basicsAside(
    ArtworkDraftsProvider drafts,
    ArtworkDraftState draft,
  ) {
    final l10n = AppLocalizations.of(context)!;
    final type = KubusFamilyType.of(context);
    final colors = KubusFamilyColors.of(context);
    final wide = KubusGrid.of(context).isDesktop;
    final forced = widget.forceDraftOnly;
    final busy = draft.isSubmitting;
    final collab = AppConfig.isFeatureEnabled('collabInvites');
    final invites = draft.collaborationInvites.length;
    final inviting = _inviting || invites > 0;
    final editions =
        AppConfig.web3Enabled && AppConfig.allowsDestination('editions');

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        CreatorChoice<String>(
          label: l10n.artworkCreatorKindLabel,
          options: _kinds(l10n),
          selected: draft.category,
          visible: 3,
          moreLabel: l10n.commonMore,
          onSelected: busy
              ? null
              : (value) => drafts.updateBasics(
                    draftId: widget.draftId,
                    category: value,
                  ),
        ),
        const SizedBox(height: KubusSpace.s34),
        SettingsCheck(
          key: const Key('creator_keep_draft'),
          title: l10n.artworkCreatorKeepDraft,
          help: !forced
              ? l10n.artworkCreatorKeepDraftHelp
              : (AppConfig.web3Enabled
                  ? l10n.artworkCreatorDraftOnlyDao
                  : l10n.artworkCreatorDraftOnlyUntilApproval),
          value: forced || !draft.isPublic,
          onChanged: forced || busy
              ? null
              : (v) => drafts.updateBasics(
                    draftId: widget.draftId,
                    isPublic: !v,
                  ),
        ),
        if (collab) ...[
          const SizedBox(height: KubusSpace.s8),
          SettingsCheck(
            key: const Key('creator_invite'),
            title: l10n.artworkCreatorInvite,
            help: invites > 0
                ? l10n.artworkCreatorInvitesPending(invites)
                : l10n.artworkCreatorInviteHelp,
            value: inviting,
            // Queued invites are not dropped by closing the box.
            onChanged: busy || invites > 0
                ? null
                : (v) => setState(() => _inviting = v),
          ),
          if (inviting) ...[
            const SizedBox(height: KubusSpace.s13),
            DraftCollaborationInvitePanel(
              draftId: widget.draftId,
              invites: List<DraftCollaborationInvite>.unmodifiable(
                draft.collaborationInvites,
              ),
              enabled: !busy,
            ),
          ],
        ],
        const SizedBox(height: KubusSpace.s34),
        if (!wide)
          KubusFamilyBrandText(
            editions
                ? l10n.artworkCreatorAfterPublishingWeb3
                : l10n.artworkCreatorAfterPublishing,
            style: type.small,
          )
        else ...[
          Text(l10n.artworkCreatorAfterTitle, style: type.subheading),
          const SizedBox(height: KubusSpace.s8),
          Text(l10n.artworkCreatorAfterLead, style: type.small),
          for (final (glyph, title, help) in [
            (
              KubusGlyph.scan,
              l10n.artworkCreatorAfterAr,
              l10n.artworkCreatorAfterArHelp
            ),
            (
              KubusGlyph.layers,
              l10n.artworkCreatorAfterSpatial,
              l10n.artworkCreatorAfterSpatialHelp
            ),
            if (editions)
              (
                KubusGlyph.wallet,
                l10n.artworkCreatorAfterEdition,
                l10n.artworkCreatorAfterEditionHelp
              ),
          ]) ...[
            const SizedBox(height: KubusSpace.s13),
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                KubusIcon(glyph, size: 21, color: colors.ink),
                const SizedBox(width: KubusSpace.s13),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(title, style: type.body),
                      Text(help, style: type.small),
                    ],
                  ),
                ),
              ],
            ),
          ],
        ],
      ],
    );
  }

  // ---------------------------------------------------------------------------
  // Step 2: place
  // ---------------------------------------------------------------------------

  List<Widget> _place(
    ArtworkDraftsProvider drafts,
    ArtworkDraftState draft,
  ) {
    final l10n = AppLocalizations.of(context)!;
    final busy = draft.isSubmitting;
    final enabled = _isLocationEnabled(draft);
    Widget coordinate(TextEditingController controller, String label) =>
        CreatorTextBox(
          label: label,
          controller: controller,
          enabled: !busy,
          keyboardType: const TextInputType.numberWithOptions(
            decimal: true,
            signed: true,
          ),
          onChanged: (_) => _updateLocationFromFields(drafts),
        );
    return [
      SettingsCheck(
        key: const Key('creator_add_location'),
        title: l10n.artworkCreatorAddLocation,
        help: l10n.artworkCreatorAddLocationHelp,
        value: enabled,
        onChanged: busy
            ? null
            : (v) {
                drafts.updateLocation(draftId: widget.draftId, enabled: v);
                if (!v) {
                  setState(() {
                    _latController.text = '';
                    _lngController.text = '';
                    _locationNameController.text = '';
                    _problem = null;
                  });
                }
              },
      ),
      if (enabled) ...[
        const SizedBox(height: KubusSpace.s21),
        CreatorPlaceMap(
          point: draft.latitude == null ? null : _location,
          onPick: (point) {
            setState(() {
              _location = point;
              _latController.text = point.latitude.toStringAsFixed(6);
              _lngController.text = point.longitude.toStringAsFixed(6);
              _problem = null;
            });
            drafts.updateLocation(
              draftId: widget.draftId,
              enabled: true,
              locationName: _locationNameController.text.trim().isEmpty
                  ? null
                  : _locationNameController.text.trim(),
              latitude: point.latitude,
              longitude: point.longitude,
            );
          },
        ),
        const SizedBox(height: KubusSpace.s8),
        Text(
          l10n.artworkCreatorMapHint,
          style: KubusFamilyType.of(context).small,
        ),
        const SizedBox(height: KubusSpace.s21),
        CreatorTextBox(
          label: l10n.artworkCreatorPlaceName,
          hint: l10n.artworkCreatorPlaceNameHint,
          controller: _locationNameController,
          maxLength: 255,
          enabled: !busy,
          onChanged: (v) => drafts.updateLocation(
            draftId: widget.draftId,
            enabled: true,
            locationName: v.trim().isEmpty ? null : v.trim(),
            latitude: _coordinate(_latController.text),
            longitude: _coordinate(_lngController.text),
          ),
        ),
        const SizedBox(height: KubusSpace.s21),
        _pair(
          coordinate(_latController, l10n.artworkCreatorLatitude),
          coordinate(_lngController, l10n.artworkCreatorLongitude),
        ),
      ],
    ];
  }

  /// Two short fields side by side, or one under the other when narrow.
  Widget _pair(Widget first, Widget second) => LayoutBuilder(
        builder: (context, constraints) =>
            constraints.maxWidth < MediaQuery.textScalerOf(context).scale(300)
                ? Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      first,
                      const SizedBox(height: KubusSpace.s21),
                      second,
                    ],
                  )
                : Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(child: first),
                      const SizedBox(width: KubusSpace.s13),
                      Expanded(child: second),
                    ],
                  ),
      );

  // ---------------------------------------------------------------------------
  // Step 3: publish
  // ---------------------------------------------------------------------------

  Widget _reviewRow(String label, String value) {
    final type = KubusFamilyType.of(context);
    return Padding(
      padding: const EdgeInsets.only(bottom: KubusSpace.s8),
      child: MergeSemantics(
        child: Wrap(
          spacing: KubusSpace.s13,
          children: [
            SizedBox(
              width: MediaQuery.textScalerOf(context).scale(144),
              child: Text(label, style: type.small),
            ),
            KubusFamilyBrandText(value, style: type.smallStrong),
          ],
        ),
      ),
    );
  }

  String _attendanceTitle(AppLocalizations l10n, ArtworkPoapMode mode) =>
      switch (mode) {
        ArtworkPoapMode.none => l10n.artworkCreatorAttendanceNoneTitle,
        ArtworkPoapMode.existingPoap =>
          l10n.artworkCreatorAttendanceExistingTitle,
        ArtworkPoapMode.kubusPoap => l10n.artworkCreatorAttendanceCreateTitle,
      };

  List<Widget> _publishStep(
    ArtworkDraftsProvider drafts,
    ArtworkDraftState draft,
  ) {
    final l10n = AppLocalizations.of(context)!;
    final type = KubusFamilyType.of(context);
    final located = _latController.text.trim().isNotEmpty &&
        _lngController.text.trim().isNotEmpty;
    final kind = _kinds(l10n)
        .firstWhere(
          (k) => k.$1 == draft.category,
          orElse: () => (draft.category, draft.category),
        )
        .$2;
    return [
      Text(l10n.artworkCreatorReview, style: type.subheading),
      const SizedBox(height: KubusSpace.s13),
      _reviewRow(
        l10n.commonTitle,
        draft.title.trim().isEmpty
            ? l10n.artworkCreatorUntitled
            : draft.title.trim(),
      ),
      _reviewRow(l10n.artworkCreatorKindLabel, kind),
      _reviewRow(
        l10n.artworkCreatorStepPlace,
        located
            ? (_locationNameController.text.trim().isNotEmpty
                ? _locationNameController.text.trim()
                : '${_latController.text.trim()}, ${_lngController.text.trim()}')
            : l10n.artworkCreatorNotSet,
      ),
      _reviewRow(
        l10n.artworkCreatorPhotos,
        l10n.artworkCreatorPhotoCount(
          draft.gallery.length + (draft.coverBytes == null ? 0 : 1),
        ),
      ),
      _reviewRow(
        l10n.artworkCreatorAttendanceRecordsTitle,
        switch (_attendanceMode(draft)) {
          ArtworkPoapMode.none => l10n.artworkCreatorAttendanceShortNone,
          ArtworkPoapMode.existingPoap =>
            l10n.artworkCreatorAttendanceShortExisting,
          ArtworkPoapMode.kubusPoap => l10n.artworkCreatorAttendanceShortNew,
        },
      ),
      _reviewRow(
        'AR',
        draft.arEnabled ? l10n.artworkCreatorOn : l10n.artworkCreatorOff,
      ),
      if (AppConfig.isFeatureEnabled('collabInvites'))
        _reviewRow(
          l10n.collectionSettingsCollaboration,
          l10n.artworkCreatorInvitesPending(draft.collaborationInvites.length),
        ),
      const SizedBox(height: KubusSpace.s21),
      CreatorTextBox(
        label: l10n.artworkCreatorTags,
        hint: l10n.artworkCreatorTagsHint,
        controller: _tagsController,
        enabled: !draft.isSubmitting,
        onChanged: (v) =>
            drafts.updateBasics(draftId: widget.draftId, tagsCsv: v),
      ),
      const SizedBox(height: KubusSpace.s34),
      ..._extensions(drafts, draft),
    ];
  }

  List<Widget> _extensions(
    ArtworkDraftsProvider drafts,
    ArtworkDraftState draft,
  ) {
    final l10n = AppLocalizations.of(context)!;
    final type = KubusFamilyType.of(context);
    final colors = KubusFamilyColors.of(context);
    final busy = draft.isSubmitting;
    final editions =
        AppConfig.web3Enabled && AppConfig.allowsDestination('editions');
    final mintable = AppConfig.isFeatureEnabled('web3') &&
        AppConfig.isFeatureEnabled('nftMinting');
    const gap = SizedBox(height: KubusSpace.s21);

    Widget field(
      TextEditingController controller,
      String label,
      ValueChanged<String> onChanged, {
      String? hint,
      int maxLines = 1,
      int? maxLength,
      TextInputType? keyboardType,
    }) =>
        CreatorTextBox(
          label: label,
          hint: hint,
          maxLines: maxLines,
          maxLength: maxLength,
          keyboardType: keyboardType,
          controller: controller,
          enabled: !busy,
          onChanged: onChanged,
        );

    void number(String raw, void Function(int) apply) {
      final parsed = int.tryParse(raw.trim());
      if (parsed != null) apply(parsed);
    }

    void amount(String raw, void Function(double) apply) {
      final parsed = double.tryParse(raw.trim().replaceAll(',', '.'));
      if (parsed != null) apply(parsed);
    }

    const decimal = TextInputType.numberWithOptions(decimal: true);
    final titleOr = draft.title.trim().isEmpty
        ? l10n.artworkEditionDefaultsToArtworkTitle
        : draft.title.trim();

    return [
      Text(l10n.artworkCreatorExtensionsTitle, style: type.subheading),
      const SizedBox(height: KubusSpace.s8),
      Text(
        AppConfig.web3Enabled
            ? l10n.artworkCreatorOptionalExtensionsDescription
            : l10n.artworkCreatorOptionalExtensionsPlain,
        style: type.small,
      ),
      const SizedBox(height: KubusSpace.s13),

      // --- Digital edition ---
      if (editions)
        SettingsCheck(
          key: const Key('creator_edition'),
          title: l10n.artworkCreatorCreateDigitalEdition,
          help: mintable
              ? l10n.artworkCreatorDigitalEditionWalletRequired
              : l10n.artworkCreatorDigitalEditionUnavailable,
          value: draft.mintNftAfterPublish,
          onChanged: mintable && !busy
              ? (v) => drafts.updateOptionalFeatures(
                    draftId: widget.draftId,
                    mintNftAfterPublish: v,
                  )
              : null,
        ),
      if (editions && draft.mintNftAfterPublish) ...[
        gap,
        field(
          _nftSeriesNameController,
          l10n.artworkEditionSeriesNameLabel,
          (v) => drafts.updateOptionalFeatures(
            draftId: widget.draftId,
            nftSeriesName: v,
          ),
          hint: titleOr,
        ),
        gap,
        field(
          _nftSeriesDescriptionController,
          l10n.artworkEditionSeriesDescriptionLabel,
          (v) => drafts.updateOptionalFeatures(
            draftId: widget.draftId,
            nftSeriesDescription: v,
          ),
          hint: l10n.artworkEditionDefaultsToArtworkDescription,
          maxLines: 3,
        ),
        gap,
        _pair(
          field(
            _nftSupplyController,
            l10n.artworkEditionSizeLabel,
            (v) => number(
              v,
              (n) => drafts.updateOptionalFeatures(
                draftId: widget.draftId,
                nftTotalSupply: n,
              ),
            ),
            keyboardType: TextInputType.number,
          ),
          field(
            _nftMintPriceController,
            l10n.artworkEditionPriceKub8Label,
            (v) => amount(
              v,
              (n) => drafts.updateOptionalFeatures(
                draftId: widget.draftId,
                nftMintPrice: n,
              ),
            ),
            keyboardType: decimal,
          ),
        ),
        gap,
        field(
          _nftRoyaltyController,
          l10n.artworkEditionCreatorRoyaltyLabel,
          (v) => amount(
            v,
            (n) => drafts.updateOptionalFeatures(
              draftId: widget.draftId,
              nftRoyaltyPercent: n,
            ),
          ),
          keyboardType: decimal,
        ),
      ],

      // --- Attendance record ---
      if (AppConfig.isFeatureEnabled('attendance')) ...[
        gap,
        CreatorChoice<ArtworkPoapMode>(
          label: l10n.artworkCreatorAttendanceRecordsTitle,
          options: [
            for (final mode in ArtworkPoapMode.values)
              if (AppConfig.web3Enabled || mode != ArtworkPoapMode.kubusPoap)
                (mode, _attendanceTitle(l10n, mode)),
          ],
          selected: _attendanceMode(draft),
          help: switch (_attendanceMode(draft)) {
            ArtworkPoapMode.none =>
              l10n.artworkCreatorAttendanceNoneDescription,
            ArtworkPoapMode.existingPoap =>
              l10n.artworkCreatorAttendanceExistingDescription,
            ArtworkPoapMode.kubusPoap =>
              l10n.artworkCreatorAttendanceCreateDescription,
          },
          onSelected: busy
              ? null
              : (mode) => drafts.updateOptionalFeatures(
                    draftId: widget.draftId,
                    poapMode: mode,
                  ),
        ),
        if (_attendanceMode(draft) == ArtworkPoapMode.existingPoap) ...[
          gap,
          field(
            _poapEventIdController,
            maxLength: 100,
            l10n.artworkCreatorAttendanceEventIdLabel,
            (v) => drafts.updateOptionalFeatures(
              draftId: widget.draftId,
              poapEventId: v,
            ),
            hint: l10n.artworkCreatorAttendanceEventIdHint,
          ),
          gap,
          field(
            _poapClaimUrlController,
            l10n.artworkCreatorAttendanceRecordUrlOptionalLabel,
            (v) => drafts.updateOptionalFeatures(
              draftId: widget.draftId,
              poapClaimUrl: v,
            ),
            hint: l10n.artworkCreatorAttendanceRecordLinkHint,
          ),
        ],
        if (_attendanceMode(draft) == ArtworkPoapMode.kubusPoap) ...[
          gap,
          field(
            _poapRewardAmountController,
            l10n.artworkCreatorAttendanceRecognitionAmountLabel,
            (v) => number(
              v,
              (n) => drafts.updateOptionalFeatures(
                draftId: widget.draftId,
                poapRewardAmount: n,
              ),
            ),
            keyboardType: TextInputType.number,
          ),
          gap,
          field(
            _poapClaimDaysController,
            l10n.artworkCreatorAttendanceClaimWindowLabel,
            (v) => number(
              v,
              (n) => drafts.updateOptionalFeatures(
                draftId: widget.draftId,
                poapClaimDurationDays: n,
              ),
            ),
            keyboardType: TextInputType.number,
          ),
          gap,
          field(
            _poapTitleController,
            l10n.artworkCreatorAttendanceBadgeTitleLabel,
            (v) => drafts.updateOptionalFeatures(
              draftId: widget.draftId,
              poapTitle: v,
            ),
            hint: titleOr,
          ),
          gap,
          field(
            _poapDescriptionController,
            l10n.artworkCreatorAttendanceBadgeDescriptionLabel,
            (v) => drafts.updateOptionalFeatures(
              draftId: widget.draftId,
              poapDescription: v,
            ),
            hint: l10n.artworkEditionDefaultsToArtworkDescription,
            maxLines: 3,
          ),
          gap,
          CreatorListRow(
            title: l10n.artworkCreatorAttendanceBadgeImageLabel,
            meta: draft.poapImageBytes == null
                ? l10n.artworkCreatorAttendanceUsesArtworkCover
                : (draft.poapImageFileName ??
                    l10n.artworkCreatorCustomImageLabel),
            thumb: draft.poapImageBytes == null
                ? const SizedBox.shrink()
                : Image.memory(draft.poapImageBytes!, fit: BoxFit.cover),
          ),
          Wrap(
            spacing: KubusSpace.s21,
            children: [
              CreatorLink(
                isInkAction: true,
                label: l10n.commonUpload,
                icon: KubusGlyph.upload,
                onPressed:
                    busy ? null : () => unawaited(_pickPoapImage(drafts)),
              ),
              if (draft.poapImageBytes != null)
                CreatorLink(
                  isInkAction: true,
                  label: l10n.artworkCreatorAttendanceUseCoverInstead,
                  onPressed:
                      busy ? null : () => drafts.clearPoapImage(widget.draftId),
                ),
            ],
          ),
          Text(
            l10n.artworkCreatorAttendanceGeneratedAfterPublish,
            style: type.small,
          ),
        ],
        if (AppConfig.web3Enabled) _feeEstimate(drafts, draft),
      ] else ...[
        gap,
        Text(l10n.artworkDraftAttendanceUnavailable, style: type.small),
      ],

      // --- AR ---
      gap,
      SettingsCheck(
        key: const Key('creator_ar'),
        title: l10n.artworkCreatorEnableAr,
        help: AppConfig.isFeatureEnabled('ar')
            ? l10n.artworkCreatorArAfterPublish
            : l10n.artworkCreatorArUnavailable,
        value: draft.arEnabled,
        onChanged: AppConfig.isFeatureEnabled('ar') && !busy
            ? (v) => drafts.updateOptionalFeatures(
                  draftId: widget.draftId,
                  arEnabled: v,
                )
            : null,
      ),
      if (busy) ...[
        gap,
        KubusMeterBar(
          progress: draft.uploadProgress.clamp(0, 1),
          color: colors.ink,
          trackColor: colors.offset,
          height: 8,
        ),
        const SizedBox(height: KubusSpace.s8),
        Text(
          l10n.artworkCreatorPublishing(
            (draft.uploadProgress * 100).clamp(0, 100).round(),
          ),
          style: type.small,
        ),
      ],
    ];
  }

  Widget _feeEstimate(
    ArtworkDraftsProvider drafts,
    ArtworkDraftState draft,
  ) {
    if (_attendanceMode(draft) == ArtworkPoapMode.none) {
      return const SizedBox.shrink();
    }

    _updateFeeEstimateIfNeeded(drafts, draft);
    final future = _feeFuture;
    if (future == null) return const SizedBox.shrink();

    final l10n = AppLocalizations.of(context)!;
    final type = KubusFamilyType.of(context);
    return FutureBuilder<Map<String, dynamic>?>(
      future: future,
      builder: (context, snapshot) {
        final data = snapshot.data;
        final minCost = data?['minCost'];
        final maxCost = data?['maxCost'];
        // Without a figure there is nothing to say: no block at all.
        if (minCost == null || maxCost == null) return const SizedBox.shrink();
        final explanation = (data?['explanation'] ?? '').toString().trim();
        final headline = minCost == 0 && maxCost == 0
            ? '0'
            : minCost == maxCost
                ? '$minCost'
                : '$minCost \u2013 $maxCost';

        return Padding(
          padding: const EdgeInsets.only(top: KubusSpace.s13),
          child: ColoredBox(
            color: KubusFamilyColors.of(context).panel,
            child: Padding(
              padding: const EdgeInsets.all(KubusSpace.s13),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    l10n.artworkCreatorFeeEstimateTitle,
                    style: type.small,
                  ),
                  Text(headline, style: type.subheading),
                  if (explanation.isNotEmpty)
                    Text(explanation, style: type.small),
                ],
              ),
            ),
          ),
        );
      },
    );
  }

  // ---------------------------------------------------------------------------
  // Made
  // ---------------------------------------------------------------------------

  List<Widget> _made(
    ArtworkDraftsProvider drafts,
    ArtworkDraftState draft,
    Artwork created,
  ) {
    final l10n = AppLocalizations.of(context)!;
    final type = KubusFamilyType.of(context);
    final claimUrl = (created.poapClaimUrl ?? '').trim();
    final edition = AppConfig.web3Enabled &&
        draft.mintNftAfterPublish &&
        AppConfig.isFeatureEnabled('web3') &&
        AppConfig.isFeatureEnabled('nftMinting');
    final collab = AppConfig.isFeatureEnabled('collabInvites') &&
        context.read<ProfileProvider>().isSignedIn &&
        created.id.isNotEmpty;
    Widget action(String label, KubusGlyph icon, VoidCallback onPressed) =>
        Align(
          alignment: AlignmentDirectional.centerStart,
          child: CreatorLink(label: label, icon: icon, onPressed: onPressed),
        );
    return [
      Semantics(
        liveRegion: true,
        child: Text(
          created.isPublic
              ? l10n.artworkCreatorLive
              : l10n.artworkCreatorSavedDraft,
          style: type.heading,
        ),
      ),
      const SizedBox(height: KubusSpace.s21),
      CreatorListRow(
        title: draft.title.trim(),
        thumb: draft.coverBytes == null
            ? null
            : Image.memory(draft.coverBytes!, fit: BoxFit.cover),
      ),
      if (AppConfig.web3Enabled &&
          created.poapMode == ArtworkPoapMode.kubusPoap &&
          claimUrl.isNotEmpty) ...[
        const SizedBox(height: KubusSpace.s21),
        CreatorLabel(l10n.artworkCreatorClaimLink),
        const SizedBox(height: KubusSpace.s8),
        SelectableText(claimUrl, style: type.machine),
      ],
      const SizedBox(height: KubusSpace.s21),
      Wrap(
        spacing: KubusSpace.s21,
        runSpacing: KubusSpace.s13,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          CreatorButton(
            label: l10n.artworkCreatorOpenArtwork,
            minWidth: 204,
            onPressed: () => unawaited(
              openArtwork(
                context,
                created.id,
                source: 'artwork_creator',
                overShell: true,
              ),
            ),
          ),
          CreatorLink(
            label: l10n.commonDone,
            onPressed: () => _done(drafts, created),
          ),
        ],
      ),
      const SizedBox(height: KubusSpace.s21),
      if (draft.arEnabled)
        action(
          l10n.artworkCreatorManageAr,
          KubusGlyph.scan,
          () => unawaited(_openArManager(created.id)),
        ),
      if (edition)
        action(
          l10n.artworkCreatorCreateEditionSeries,
          KubusGlyph.token,
          () => unawaited(_mintNftForCreated(draft: draft)),
        ),
      if (collab) ...[
        const SizedBox(height: KubusSpace.s34),
        Text(l10n.collectionSettingsCollaboration, style: type.subheading),
        CollaborationPanel(
          entityType: 'artwork',
          entityId: created.id,
          myRole: 'owner',
          embedded: true,
        ),
      ],
      const SizedBox(height: KubusSpace.s34),
      Text(
        '${l10n.artworkCreatorArtworkId} ${created.id}',
        style: type.machine,
      ),
    ];
  }

  // ---------------------------------------------------------------------------
  // Build
  // ---------------------------------------------------------------------------

  Widget _footer(
    ArtworkDraftsProvider drafts,
    ArtworkDraftState draft,
  ) {
    final l10n = AppLocalizations.of(context)!;
    final wide = KubusGrid.of(context).isDesktop;
    final step = draft.currentStep;
    final toDraft = widget.forceDraftOnly || !draft.isPublic;
    // What the last press said wins over an older publish error.
    final problem = _problem ?? draft.submitError;

    final Widget primary = step < 2
        ? CreatorButton(
            key: const Key('creator_next'),
            label: step == 0
                ? l10n.artworkCreatorNextPlace
                : l10n.artworkCreatorNextPublish,
            minWidth: 204,
            onPressed: () => _next(drafts, draft),
          )
        : CreatorButton(
            key: const Key('creator_publish'),
            label: toDraft ? l10n.artworkCreatorSaveDraft : l10n.commonPublish,
            busy: draft.isSubmitting,
            minWidth: 204,
            onPressed: () => unawaited(_publishDraft(drafts)),
          );

    final Widget? secondary = step > 0
        ? CreatorLink(
            isInkAction: true,
            label: l10n.commonBack,
            onPressed:
                draft.isSubmitting ? null : () => _goTo(drafts, step - 1),
          )
        : wide
            ? CreatorButton(
                label: l10n.artworkCreatorDiscard,
                filled: false,
                minWidth: 160,
                onPressed: () => Navigator.of(context).maybePop(),
              )
            : null;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (problem != null) ...[
          CreatorProblem(problem),
          const SizedBox(height: KubusSpace.s13),
        ],
        Wrap(
          alignment: secondary == null
              ? WrapAlignment.end
              : WrapAlignment.spaceBetween,
          crossAxisAlignment: WrapCrossAlignment.center,
          spacing: KubusSpace.s13,
          runSpacing: KubusSpace.s13,
          children: [if (secondary != null) secondary, primary],
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;

    return Consumer<ArtworkDraftsProvider>(
      builder: (context, drafts, _) {
        _creatorRoute ??= ModalRoute.of(context);
        final shellScope = DesktopShellScope.read(context);
        final shellIdentity = shellScope?.currentScreenIdentity;
        final draft = drafts.getDraft(widget.draftId);
        if (draft == null) {
          final route = _creatorRoute;
          if (route != null &&
              !_creatorRouteLeaving &&
              !_missingRouteDismissScheduled) {
            _missingRouteDismissScheduled = true;
            WidgetsBinding.instance.addPostFrameCallback((_) {
              if (!mounted ||
                  _creatorRouteLeaving ||
                  drafts.getDraft(widget.draftId) != null ||
                  !route.isActive) {
                return;
              }
              if (shellIdentity != null) {
                shellScope?.removeScreen?.call(shellIdentity);
              } else {
                route.navigator?.removeRoute(route);
              }
            });
          }
          return const SizedBox.shrink();
        }

        if (!_didInitFromDraft) {
          _applyDraftToControllers(draft);
          if (widget.forceDraftOnly && draft.isPublic) {
            WidgetsBinding.instance.addPostFrameCallback((_) {
              drafts.updateBasics(draftId: widget.draftId, isPublic: false);
            });
          }
          _didInitFromDraft = true;
        }

        final created = draft.createdArtwork;
        final step = draft.currentStep.clamp(0, 2);
        final dirty = created == null &&
            (draft.hasInput ||
                _latController.text.isNotEmpty ||
                _lngController.text.isNotEmpty ||
                _locationNameController.text.isNotEmpty);

        return CreatorUnsavedGuard(
          dirty: dirty,
          busy: draft.isSubmitting,
          onLeft: () {
            _creatorRouteLeaving = true;
            drafts.disposeDraft(widget.draftId);
          },
          child: Form(
            key: _formKey,
            child: CreatorFrame(
              title: l10n.artworkCreatorWord,
              steps: created != null
                  ? const []
                  : [
                      CreatorStep(
                        l10n.artworkCreatorStepBasics,
                        l10n.artworkCreatorStepBasicsHint,
                      ),
                      CreatorStep(
                        l10n.artworkCreatorStepPlace,
                        l10n.artworkCreatorStepPlaceHint,
                      ),
                      CreatorStep(
                        l10n.commonPublish,
                        l10n.artworkCreatorStepPublishHint,
                      ),
                    ],
              current: step,
              reveal: _reveal,
              onStep: (next) {
                if (!draft.isSubmitting) _goTo(drafts, next);
              },
              onBack: () {
                if (created == null && step > 0 && !draft.isSubmitting) {
                  _goTo(drafts, step - 1);
                } else {
                  Navigator.of(context).maybePop();
                }
              },
              closeLabel: created == null
                  ? l10n.artworkCreatorDiscard
                  : l10n.commonClose,
              aside: created == null && step == 0
                  ? _basicsAside(drafts, draft)
                  : null,
              footer: created == null ? _footer(drafts, draft) : null,
              children: created != null
                  ? _made(drafts, draft, created)
                  : switch (step) {
                      0 => _basics(drafts, draft),
                      1 => _place(drafts, draft),
                      _ => _publishStep(drafts, draft),
                    },
            ),
          ),
        );
      },
    );
  }
}
