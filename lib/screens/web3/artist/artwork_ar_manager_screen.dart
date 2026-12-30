import 'dart:async';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:art_kubus/l10n/app_localizations.dart';
import 'package:art_kubus/config/config.dart';
import 'package:art_kubus/widgets/kubus_snackbar.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:art_kubus/screens/desktop/desktop_shell_scope.dart';
import 'package:provider/provider.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../models/ar_config.dart';
import '../../../models/artwork.dart';
import '../../../providers/artwork_ar_config_provider.dart';
import '../../../providers/artwork_provider.dart';
import '../../../providers/collab_provider.dart';
import '../../../providers/profile_provider.dart';
import '../../../providers/wallet_provider.dart';
import '../../../providers/web3provider.dart';
import '../../../utils/kubus_color_roles.dart';
import '../../../utils/maplibre_style_utils.dart';
import '../../../utils/media_url_resolver.dart';
import '../../../utils/artwork_media_resolver.dart';
import '../../../utils/wallet_utils.dart';
import '../../../services/public_entity_load_outcome.dart';
import '../../../utils/kubus_family_tokens.dart';
import '../../../widgets/common/artwork_cover_fallback.dart';
import '../../../widgets/common/kubus_cached_image.dart';
import '../../../widgets/common/kubus_glyph.dart';
import '../../../widgets/creator/flat/creator_fields.dart';
import '../../../widgets/creator/flat/creator_no_access.dart';
import '../../../widgets/creator/flat/creator_frame.dart';
import '../../../widgets/creator/flat/creator_list_row.dart';
import '../../../widgets/creator/flat/unsaved_guard.dart';
import '../../../widgets/home/home_parts.dart';
import '../../../widgets/public_entity_not_found_body.dart';
import '../../../widgets/spatial/spatial_account_rebuild.dart';
import '../../../widgets/states/kubus_product_states.dart';
import '../../../widgets/navigation/kubus_island.dart';

const int _kMinMarkerPx = 512;
const int _kMaxMarkerPx = 4096;

class ArtworkArManagerScreen extends StatefulWidget
    with DesktopPageHead
    implements KubusIslandAware {
  final String artworkId;

  const ArtworkArManagerScreen({
    super.key,
    required this.artworkId,
  });

  @override
  bool get ownsDesktopBack => true;

  @override
  bool get fillsWindow => false;

  @override
  State<ArtworkArManagerScreen> createState() => _ArtworkArManagerScreenState();
}

class _ArtworkArManagerScreenState extends State<ArtworkArManagerScreen>
    with SpatialAccountRebuild<ArtworkArManagerScreen> {
  static const List<int> _pngSignature = <int>[
    0x89,
    0x50,
    0x4E,
    0x47,
    0x0D,
    0x0A,
    0x1A,
    0x0A
  ];

  static const int _defaultMarkerSizePx = 1024;
  int _markerSizePx = _defaultMarkerSizePx;
  bool _requestedArtwork = false;
  bool _loadingArtwork = true;
  bool _artworkLoadFailed = false;
  bool _artworkGone = false;
  bool _permissionDenied = false;
  bool _configLoadFailed = false;
  bool _saving = false;
  bool _draftDirty = false;
  String? _problem;
  String? _loadedArConfigId;
  int _artworkRead = 0;

  /// The drafts of the former account are gone (see the provider); the page
  /// asks again what this account may do here.
  @override
  void onAccountIdentityChanged() {
    _draftDirty = false;
    _markerSizePx = _defaultMarkerSizePx;
    _saving = false;
    _configLoadFailed = false;
    _problem = null;
    _loadedArConfigId = null;
    unawaited(_loadArtwork());
  }

  /// Whether [state] still is what the page shows: an account change in the
  /// meantime replaced it.
  bool _isCurrent(ArtworkArConfigProvider provider, Object state) =>
      mounted && identical(provider.stateFor(widget.artworkId), state);

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();

    if (!_requestedArtwork) {
      _requestedArtwork = true;
      WidgetsBinding.instance.addPostFrameCallback((_) async {
        if (!mounted) return;
        await _loadArtwork();
      });
    }

    final artwork =
        context.read<ArtworkProvider>().getArtworkById(widget.artworkId);
    final arConfigId = artwork?.arConfigId;
    if (arConfigId != null &&
        arConfigId.trim().isNotEmpty &&
        arConfigId != _loadedArConfigId) {
      _loadedArConfigId = arConfigId;
      WidgetsBinding.instance.addPostFrameCallback((_) async {
        if (!mounted) return;
        await _loadArConfig(arConfigId);
      });
    }
  }

  Future<void> _loadArtwork() async {
    final provider = context.read<ArtworkProvider>();
    final collabs = AppConfig.isFeatureEnabled('collabInvites')
        ? context.read<CollabProvider>()
        : null;
    final run = ++_artworkRead;
    var gone = false, failed = false, denied = false;
    setState(() {
      _loadingArtwork = true;
      _artworkLoadFailed = false;
      _artworkGone = false;
      _permissionDenied = false;
      _problem = null;
    });
    try {
      var artwork = await provider.fetchArtworkIfNeeded(widget.artworkId);
      if (artwork == null) {
        gone = true;
        return;
      }
      if (!artwork.isPublic && !artwork.mediaPreviewProvided) {
        artwork = await provider.refreshArtworkDetailMetadata(widget.artworkId);
        if (provider.detailRefreshFoundNotFound(widget.artworkId)) {
          gone = true;
          return;
        }
        if (artwork == null) {
          failed = true;
          return;
        }
      }
      if (collabs != null && !_ownsArtwork(artwork)) {
        try {
          await collabs.loadCollaborators(
            'artwork',
            artwork.id,
            refresh: true,
            showLoadingIndicator: false,
          );
        } catch (error) {
          if (isEntityNotFoundError(error)) {
            gone = true;
          } else if (isEntityForbiddenError(error)) {
            denied = true;
          } else {
            failed = true;
          }
          return;
        }
      }
      if (!_canEditArtwork(artwork)) denied = true;
    } catch (error) {
      if (isEntityNotFoundError(error)) {
        gone = true;
      } else if (isEntityForbiddenError(error)) {
        denied = true;
      } else {
        failed = true;
      }
    } finally {
      // A read begun for another account says nothing about this one.
      if (mounted && run == _artworkRead) {
        setState(() {
          _loadingArtwork = false;
          _artworkGone = gone;
          _artworkLoadFailed = failed;
          _permissionDenied = denied;
        });
      }
    }
  }

  Future<void> _loadArConfig(
    String arConfigId, {
    bool keepDraft = false,
  }) async {
    final provider = context.read<ArtworkArConfigProvider>();
    final state = provider.stateFor(widget.artworkId);
    final draftMode = keepDraft && _draftDirty ? state.markerMode : null;
    await provider.loadExisting(
      artworkId: widget.artworkId,
      arConfigId: arConfigId,
    );
    if (!_isCurrent(provider, state)) return;
    // Putting the choice back clears the provider's error: read it first.
    final failed = state.error != null;
    if (draftMode != null) {
      provider.setMarkerMode(widget.artworkId, draftMode);
    }
    setState(() {
      _configLoadFailed = failed;
      if (!_configLoadFailed && draftMode == null) _draftDirty = false;
    });
  }

  Future<void> _retryArConfig() async {
    final id = context
        .read<ArtworkProvider>()
        .getArtworkById(widget.artworkId)
        ?.arConfigId;
    if (id == null || id.trim().isEmpty) return;
    await _loadArConfig(id, keepDraft: true);
  }

  bool _ownsArtwork(Artwork artwork) {
    if (artwork.viewerIsOwner == true) return true;
    final viewerWallet = WalletUtils.canonical(
      context.read<ProfileProvider>().currentUser?.walletAddress,
    );
    return viewerWallet.isNotEmpty &&
        WalletUtils.equals(viewerWallet, artwork.walletAddress);
  }

  int? _roleRank(String? role) => switch ((role ?? '').trim().toLowerCase()) {
        'owner' || 'creator' || 'author' => 5,
        'admin' => 4,
        'publisher' => 3,
        'editor' => 2,
        'curator' => 1,
        'viewer' => 0,
        _ => null,
      };

  bool _canEditArtwork(Artwork artwork) {
    if (_ownsArtwork(artwork)) return true;
    if (!AppConfig.isFeatureEnabled('collabInvites')) return false;
    final profile = context.read<ProfileProvider>();
    final userId = profile.currentUser?.id.trim() ?? '';
    final viewerWallet = WalletUtils.canonical(
      profile.currentUser?.walletAddress,
    );
    final members = context.read<CollabProvider>().collaboratorsFor(
          'artwork',
          artwork.id,
        );
    for (final member in members) {
      final matchesId = userId.isNotEmpty && member.userId == userId;
      final memberWallet = WalletUtils.canonical(member.user?.walletAddress);
      final matchesWallet = viewerWallet.isNotEmpty &&
          ((memberWallet.isNotEmpty &&
                  WalletUtils.equals(memberWallet, viewerWallet)) ||
              WalletUtils.equals(member.userId, viewerWallet));
      if ((matchesId || matchesWallet) && (_roleRank(member.role) ?? -1) >= 2) {
        return true;
      }
    }
    return false;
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

  String _resolveWalletAddress(BuildContext context) {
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

  bool _canManageArConfiguration(BuildContext context) {
    final artwork =
        context.read<ArtworkProvider>().getArtworkById(widget.artworkId);
    if (artwork == null || !_canEditArtwork(artwork)) return false;
    if (AppConfig.web3Enabled) {
      return _resolveWalletAddress(context).isNotEmpty;
    }
    return context.read<ProfileProvider>().isSignedIn;
  }

  String? _resolveArAuthWallet(BuildContext context) =>
      AppConfig.web3Enabled ? _resolveWalletAddress(context) : null;

  void _showArAuthorizationMessage(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    ScaffoldMessenger.of(context).showKubusSnackBar(
      SnackBar(
        content: Text(AppConfig.web3Enabled
            ? l10n.communityCommentAuthRequiredToast
            : l10n.authSignInToContinue),
      ),
    );
  }

  bool _isPng(Uint8List bytes) {
    if (bytes.length < _pngSignature.length) return false;
    for (var i = 0; i < _pngSignature.length; i++) {
      if (bytes[i] != _pngSignature[i]) return false;
    }
    return true;
  }

  Future<void> _pickPngMarker(ArtworkArConfigProvider provider) async {
    final l10n = AppLocalizations.of(context)!;
    final messenger = ScaffoldMessenger.of(context);
    // The file belongs to the account that opened the picker.
    final state = provider.stateFor(widget.artworkId);

    final picked = await FilePicker.platform.pickFiles(
      type: FileType.custom,
      withData: true,
      allowedExtensions: const ['png'],
    );
    final file = picked?.files.single;
    final bytes = file?.bytes;
    if (!_isCurrent(provider, state)) return;
    if (bytes == null || bytes.isEmpty) return;

    if (!_isPng(bytes)) {
      messenger.showKubusSnackBar(
          SnackBar(content: Text(l10n.arMarkerManagerOnlyPngToast)));
      return;
    }

    final decoded = await _decodeImage(bytes);
    if (!_isCurrent(provider, state)) return;
    if (decoded == null) {
      messenger.showKubusSnackBar(
          SnackBar(content: Text(l10n.commonActionFailedToast)));
      return;
    }

    final w = decoded.width;
    final h = decoded.height;
    if (w != h) {
      messenger.showKubusSnackBar(
          SnackBar(content: Text(l10n.arMarkerManagerSquareRequiredToast)));
      return;
    }
    if (w < 512) {
      messenger.showKubusSnackBar(SnackBar(
          content: Text(l10n.arMarkerManagerTooSmallToast(_kMinMarkerPx))));
      return;
    }
    if (w > 4096) {
      messenger.showKubusSnackBar(SnackBar(
          content: Text(l10n.arMarkerManagerTooLargeToast(_kMaxMarkerPx))));
      return;
    }

    provider.setPendingUpload(
      artworkId: widget.artworkId,
      bytes: bytes,
      fileName: (file?.name ?? 'marker.png').trim().isEmpty
          ? 'marker.png'
          : file!.name,
    );
    setState(() {
      _draftDirty = true;
      _problem = null;
    });
  }

  Future<void> _generateMarker() async {
    final l10n = AppLocalizations.of(context)!;
    if (!_canManageArConfiguration(context)) {
      _showArAuthorizationMessage(context);
      return;
    }
    final provider = context.read<ArtworkArConfigProvider>();
    setState(() => _problem = null);
    final subjectColor = MapLibreStyleUtils.hexRgb(
      KubusColorRoles.of(context).web3ArtistStudioAccent,
    );
    final state = provider.stateFor(widget.artworkId);
    await provider.autogenerateMarker(
      artworkId: widget.artworkId,
      walletAddress: _resolveArAuthWallet(context),
      subjectColor: subjectColor,
      markerSizePx: _markerSizePx,
    );
    if (!_isCurrent(provider, state)) return;
    final failed = provider.stateFor(widget.artworkId).error != null;
    setState(() {
      _draftDirty = _draftDirty || !failed;
      if (failed) _problem = l10n.commonActionFailedToast;
    });
  }

  Future<void> _uploadMarker() async {
    final l10n = AppLocalizations.of(context)!;
    if (!_canManageArConfiguration(context)) {
      _showArAuthorizationMessage(context);
      return;
    }
    final provider = context.read<ArtworkArConfigProvider>();
    setState(() => _problem = null);
    final state = provider.stateFor(widget.artworkId);
    await provider.uploadMarker(
      artworkId: widget.artworkId,
      walletAddress: _resolveArAuthWallet(context),
    );
    if (!_isCurrent(provider, state)) return;
    final failed = provider.stateFor(widget.artworkId).error != null;
    setState(() {
      if (failed) _problem = l10n.commonActionFailedToast;
      _draftDirty = true;
    });
  }

  Future<void> _finalize() async {
    if (_saving) return;
    final l10n = AppLocalizations.of(context)!;
    if (!_canManageArConfiguration(context)) {
      _showArAuthorizationMessage(context);
      return;
    }
    final provider = context.read<ArtworkArConfigProvider>();
    final state = provider.stateFor(widget.artworkId);
    setState(() {
      _saving = true;
      _problem = null;
    });
    try {
      final saved = await provider.finalize(
        artworkId: widget.artworkId,
        walletAddress: _resolveArAuthWallet(context),
      );
      if (!mounted || !_isCurrent(provider, state)) return;
      if (!saved) {
        setState(() => _problem = l10n.arMarkerManagerSaveFailedToast);
        return;
      }
      setState(() {
        _draftDirty = false;
        _problem = null;
      });
      ScaffoldMessenger.of(context).showKubusSnackBar(
        SnackBar(content: Text(l10n.arMarkerManagerSavedToast)),
      );
    } catch (_) {
      if (mounted) {
        setState(() => _problem = l10n.arMarkerManagerSaveFailedToast);
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _openExternalUrl(String url) async {
    final trimmed = url.trim();
    if (trimmed.isEmpty) return;
    final uri = Uri.tryParse(trimmed);
    if (uri == null) return;
    await launchUrl(uri, mode: LaunchMode.externalApplication);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final artwork =
        context.watch<ArtworkProvider>().getArtworkById(widget.artworkId);
    final arProvider = context.watch<ArtworkArConfigProvider>();
    final arState = arProvider.stateFor(widget.artworkId);
    final config = arState.config;
    final resolvedMarkerUrl = MediaUrlResolver.resolveDisplayUrl(
      config?.markerAssetUrl,
    );
    final hosted = DesktopPagePresentation.maybeOf(context) != null;

    Widget content;
    if (_loadingArtwork) {
      content = const KubusPageLoading.reading();
    } else if (_artworkLoadFailed) {
      content = HomeMessage(
        l10n.commonDidNotLoad,
        retry: () => unawaited(_loadArtwork()),
      );
    } else if (_artworkGone || artwork == null) {
      content = PublicEntityNotFoundBody(
        sentence: l10n.activationActionTargetUnavailableToast,
        showBack: !hosted,
        reserveCompactRail: true,
      );
    } else if (_configLoadFailed && config == null) {
      content = HomeMessage(
        l10n.commonDidNotLoad,
        retry: () => unawaited(_retryArConfig()),
      );
    } else if (arState.isLoading && config == null) {
      content = const KubusPageLoading.reading();
    } else {
      final coverUrl = ArtworkMediaResolver.resolveCover(artwork: artwork);
      final fallback = ArtworkCoverFallback(recordId: artwork.id, small: true);
      final Widget cover = coverUrl == null || coverUrl.trim().isEmpty
          ? fallback
          : KubusCachedImage(
              imageUrl: coverUrl,
              fit: BoxFit.cover,
              errorBuilder: (_, __, ___) => fallback,
            );
      content = Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (_configLoadFailed) ...[
            HomeMessage(
              l10n.commonDidNotLoad,
              retry: () => unawaited(_retryArConfig()),
            ),
            const SizedBox(height: KubusSpace.s21),
          ],
          CreatorListRow(
            title: artwork.title,
            meta: l10n.arMarkerManagerSubtitle,
            wrapText: true,
            thumb: cover,
          ),
          const SizedBox(height: KubusSpace.s21),
          CreatorChoice<ArMarkerMode>(
            label: l10n.arMarkerManagerModeTitle,
            options: [
              (
                ArMarkerMode.autoGenerated,
                l10n.arMarkerManagerAutoGenerateTitle,
              ),
              (
                ArMarkerMode.userUploaded,
                l10n.arMarkerManagerUploadOwnTitle,
              ),
            ],
            selected: arState.markerMode,
            onSelected: arState.isLoading
                ? null
                : (mode) {
                    arProvider.setMarkerMode(widget.artworkId, mode);
                    setState(() {
                      _draftDirty = true;
                      _problem = null;
                    });
                  },
            help: arState.markerMode == ArMarkerMode.autoGenerated
                ? l10n.arMarkerManagerAutoGenerateSubtitle
                : l10n.arMarkerManagerUploadOwnSubtitle(
                    _kMinMarkerPx,
                    _kMaxMarkerPx,
                  ),
          ),
          const SizedBox(height: KubusSpace.s21),
          if (arState.markerMode == ArMarkerMode.autoGenerated) ...[
            CreatorChoice<int>(
              label: l10n.arMarkerManagerSizeLabel,
              options: const [
                (512, '512'),
                (1024, '1024'),
                (1536, '1536'),
                (2048, '2048'),
              ],
              selected: _markerSizePx,
              onSelected: arState.isLoading
                  ? null
                  : (size) => setState(() {
                        _markerSizePx = size;
                        _draftDirty = true;
                        _problem = null;
                      }),
            ),
            const SizedBox(height: KubusSpace.s13),
            CreatorButton(
              label: config == null
                  ? l10n.arMarkerManagerGenerateButton
                  : l10n.arMarkerManagerRegenerateButton,
              icon: KubusGlyph.ar,
              busy: arState.isLoading,
              onPressed: arState.isLoading ? null : _generateMarker,
            ),
          ] else ...[
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                CreatorLabel(l10n.arMarkerManagerRequirementsTitle),
                const SizedBox(height: KubusSpace.s8),
                Text(
                  l10n.arMarkerManagerRequirementsBody(
                    _kMinMarkerPx,
                    _kMaxMarkerPx,
                  ),
                  style: KubusFamilyType.of(context).body,
                ),
              ],
            ),
            const SizedBox(height: KubusSpace.s13),
            CreatorPickBox<Uint8List>(
              label: l10n.arMarkerManagerUploadOwnTitle,
              value: arState.pendingUploadBytes,
              text: arState.pendingUploadFileName ??
                  l10n.arMarkerManagerSelectPngButton,
              onPick:
                  arState.isLoading ? () {} : () => _pickPngMarker(arProvider),
              onClear: arState.pendingUploadBytes == null
                  ? null
                  : () {
                      arProvider.clearPendingUpload(widget.artworkId);
                      setState(() {
                        _draftDirty = true;
                        _problem = null;
                      });
                    },
              clearLabel: l10n.commonCancel,
            ),
            if (arState.pendingUploadBytes != null) ...[
              const SizedBox(height: KubusSpace.s13),
              SizedBox(
                height: 220,
                child: Image.memory(
                  arState.pendingUploadBytes!,
                  fit: BoxFit.contain,
                  semanticLabel: arState.pendingUploadFileName,
                ),
              ),
              CreatorButton(
                label: l10n.arMarkerManagerUploadButton,
                icon: KubusGlyph.upload,
                busy: arState.isLoading,
                onPressed: arState.isLoading ? null : _uploadMarker,
              ),
            ],
          ],
          if (_problem != null) ...[
            const SizedBox(height: KubusSpace.s13),
            CreatorProblem(_problem!),
          ],
          if (resolvedMarkerUrl != null &&
              resolvedMarkerUrl.trim().isNotEmpty) ...[
            const SizedBox(height: KubusSpace.s34),
            CreatorListRow(
              title: l10n.arMarkerManagerPreviewTitle,
              thumb: KubusCachedImage(
                imageUrl: resolvedMarkerUrl,
                fit: BoxFit.contain,
                errorBuilder: (_, __, ___) => fallback,
              ),
              trailing: [
                CreatorLink(
                  label: l10n.arMarkerManagerDownloadButton,
                  onPressed: () => _openExternalUrl(resolvedMarkerUrl),
                ),
              ],
            ),
            const SizedBox(height: KubusSpace.s13),
            SizedBox(
              width: double.infinity,
              child: CreatorButton(
                label: l10n.commonSave,
                icon: KubusGlyph.check,
                busy: _saving,
                onPressed: _saving || arState.isLoading ? null : _finalize,
              ),
            ),
          ],
        ],
      );
    }

    final sharedState = _artworkGone ||
        _permissionDenied ||
        (artwork == null && !_loadingArtwork && !_artworkLoadFailed);
    if (_permissionDenied) {
      content = CreatorNoAccess(hosted: hosted);
    }

    return CreatorUnsavedGuard(
      dirty: _draftDirty || arState.pendingUploadBytes != null,
      // Reading holds nobody back; only something being sent does.
      busy: _saving || (arState.isLoading && !arState.isReading),
      child: sharedState
          ? Scaffold(
              backgroundColor: KubusFamilyColors.of(context).ground,
              body: SafeArea(child: content),
            )
          : CreatorFrame(
              title: l10n.arMarkerManagerTitle,
              steps: const [],
              current: 0,
              hosted: hosted,
              onStep: (_) {},
              onBack: () => Navigator.of(context).maybePop(),
              closeLabel: l10n.commonClose,
              // One form without steps: Back is its only way out.
              showClose: false,
              children: [content],
            ),
    );
  }
}
