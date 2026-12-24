import 'dart:math' as math;
import 'dart:typed_data';

import 'package:art_kubus/widgets/common/kubus_family_brand.dart';
import 'package:crypto/crypto.dart' as crypto;
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../l10n/app_localizations.dart';
import '../../models/spatial_upload_draft.dart';
import '../../providers/profile_provider.dart';
import '../../services/backend_api_service.dart';
import '../../services/spatial_upload_source.dart';
import '../../utils/design_tokens.dart';
import '../../widgets/detail/detail_shell_components.dart';
import '../../widgets/inline_loading.dart';
import '../../widgets/spatial/spatial_account_rebuild.dart';
import '../settings/availability_node_operator_screen.dart';
import 'artwork_spatial_review_screen.dart';
import 'artwork_spatial_source_screen.dart';
import '../../widgets/common/kubus_account_watch.dart';
import '../../widgets/common/kubus_whole_words.dart';
import '../../widgets/glass_components.dart';

class ArtworkSpatialUploadScreen extends StatefulWidget {
  const ArtworkSpatialUploadScreen({
    required this.artworkId,
    required this.accountKey,
    this.posterUrl,
    this.pickFile = pickSpatialUploadFile,
    super.key,
  });

  static const pilotArtworkId = '53b99c8b-8503-545c-8a13-55f60cfb8342';

  final String artworkId;

  /// The account the opening screen belongs to, passed by that screen. The
  /// upload is bound to it, not to whoever holds the session when its route is
  /// built: a switch that began as the route was pushed would otherwise bind
  /// the upload to the other account.
  final String accountKey;

  /// The artwork's poster, handed on to the review and source screens.
  final String? posterUrl;
  @visibleForTesting
  final Future<SpatialUploadSource?> Function() pickFile;

  @override
  State<ArtworkSpatialUploadScreen> createState() =>
      _ArtworkSpatialUploadScreenState();
}

enum _UploadPhase { loading, idle, choosing, checking, sending, removing }

enum _UploadProblem {
  unavailable,
  failed,
  unsupported,
  tooLarge,
  differentFile
}

class _UploadPaused implements Exception {
  const _UploadPaused();
}

class _ArtworkSpatialUploadScreenState extends State<ArtworkSpatialUploadScreen>
    with SpatialAccountRebuild<ArtworkSpatialUploadScreen> {
  final _api = BackendApiService();
  // The account the opening screen belongs to. A same-account token refresh
  // during an upload must not stop it, so the session is judged by account, not
  // epoch.
  late final String _accountKey = widget.accountKey;

  /// Whether requests may be sent and their answers shown. While another
  /// account's switch is being stored the commit target already names this
  /// account, but the live token still belongs to the other one, and a request
  /// sent then would carry that token. That holds for writes as much as for
  /// reads: a chunk or a draft created for the other account's token would be
  /// stored under it. Nothing is sent or shown until it is this account's live
  /// token again.
  bool get _readable =>
      mounted &&
      _api.isSessionOfAccount(_accountKey) &&
      _api.authAccountKey == _accountKey;

  /// Whether the session is still the screen's own. When it is not, the step
  /// that asked stops, and the draft is read again once the session is the
  /// screen's own, so the screen never keeps progress it has not read back.
  bool _stillOwn() {
    if (_readable) return true;
    _readDue = true;
    return false;
  }

  SpatialUploadDraft? _draft;
  _UploadPhase _phase = _UploadPhase.loading;
  _UploadProblem? _problem;
  bool _pauseRequested = false;
  bool _loaded = false;
  bool _sourceIntakeAvailable = false;

  /// Whether the draft must be read again once the session is the screen's own:
  /// the screen opened, or a read ended, while another account held it.
  bool _readDue = false;

  /// Whether the source check must run again once the session is the screen's
  /// own, for the same reason.
  bool _sourceCheckDue = false;

  /// Counts the draft reads started. Only the latest read may change the screen,
  /// so a read sent before an account change cannot land after a later one.
  int _loadSerial = 0;

  @override
  void initState() {
    super.initState();
    _load();
    _checkSourceAvailability();
  }

  /// Runs after each announced change. The draft and the source check are read
  /// again once the session is the screen's own, if they were not read for it.
  @override
  void onAccountIdentityChanged() {
    if (!_readable) return;
    if (_readDue) _load();
    if (_sourceCheckDue) _checkSourceAvailability();
  }

  Future<void> _checkSourceAvailability() async {
    if (!_readable) {
      _sourceCheckDue = true;
      return;
    }
    _sourceCheckDue = false;
    try {
      final source = await _api.getSpatialSourceIntake(widget.artworkId);
      if (!_readable) {
        _sourceCheckDue = true;
        return;
      }
      setState(() => _sourceIntakeAvailable = source != null);
    } catch (_) {
      if (!_readable) {
        _sourceCheckDue = true;
        return;
      }
      setState(() => _sourceIntakeAvailable = false);
    }
  }

  Future<void> _load() async {
    if (!_readable) {
      // Nothing is read for another account's session. The phase is not left at
      // loading: a spinner with no way to retry would stay until the screen is
      // left. The draft is read once the session is the screen's own again.
      _readDue = true;
      if (mounted) setState(() => _phase = _UploadPhase.idle);
      return;
    }
    final serial = ++_loadSerial;
    _readDue = false;
    setState(() {
      _phase = _UploadPhase.loading;
      _problem = null;
    });
    try {
      final draft = await _api.getSpatialUploadDraft(widget.artworkId);
      if (serial != _loadSerial) return;
      if (!_readable) {
        _readDue = true;
        return;
      }
      if (draft != null && draft.artworkId != widget.artworkId) {
        throw const FormatException('Unexpected spatial draft identity');
      }
      setState(() {
        _draft = draft;
        _loaded = true;
      });
    } on BackendApiRequestException catch (error) {
      if (serial != _loadSerial) return;
      if (!_readable) {
        _readDue = true;
        return;
      }
      _setProblem(error.statusCode == 404
          ? _UploadProblem.unavailable
          : _UploadProblem.failed);
    } catch (_) {
      if (serial != _loadSerial) return;
      if (!_readable) {
        _readDue = true;
        return;
      }
      _setProblem(_UploadProblem.failed);
    } finally {
      if (mounted && serial == _loadSerial) {
        setState(() => _phase = _UploadPhase.idle);
      }
    }
  }

  void _setProblem(_UploadProblem problem) {
    if (mounted) setState(() => _problem = problem);
  }

  void _ensureRunning() {
    if (!_stillOwn() || _pauseRequested) throw const _UploadPaused();
  }

  Future<Uint8List> _read(
    SpatialUploadSource source,
    int offset,
    int chunkSize,
  ) async {
    _ensureRunning();
    final end = math.min(offset + chunkSize, source.size);
    final bytes = await source.read(offset, end);
    _ensureRunning();
    if (bytes.length != end - offset) {
      throw const FormatException('Unexpected local spatial asset size');
    }
    return bytes;
  }

  Stream<List<int>> _digestInput(SpatialUploadSource source) async* {
    const chunkSize = SpatialUploadDraft.maxChunkSizeBytes;
    for (var offset = 0; offset < source.size; offset += chunkSize) {
      yield await _read(source, offset, chunkSize);
    }
  }

  Future<void> _upload() async {
    if (!_stillOwn()) return;
    setState(() {
      _problem = null;
      _phase = _UploadPhase.choosing;
      _pauseRequested = false;
    });
    try {
      final source = await widget.pickFile();
      if (source == null || !_stillOwn()) return;
      if (source.size == 0 ||
          !SpatialUploadDraft.formats.contains(source.format)) {
        _setProblem(_UploadProblem.unsupported);
        return;
      }
      if (source.size > SpatialUploadDraft.maxSizeBytes) {
        _setProblem(_UploadProblem.tooLarge);
        return;
      }
      if (_draft case final existing?) {
        if (existing.sizeBytes != source.size ||
            existing.fileName != source.name ||
            existing.format != source.format) {
          _setProblem(_UploadProblem.differentFile);
          return;
        }
      }
      setState(() => _phase = _UploadPhase.checking);
      final digest =
          (await crypto.sha256.bind(_digestInput(source)).first).toString();
      _ensureRunning();
      if (_draft case final existing?) {
        if (existing.sha256 != digest) {
          _setProblem(_UploadProblem.differentFile);
          return;
        }
      }

      var draft = await _api.createSpatialUploadDraft(
        artworkId: widget.artworkId,
        fileName: source.name,
        format: source.format,
        sizeBytes: source.size,
        sha256: digest,
      );
      if (!_stillOwn()) return;
      if (draft.artworkId != widget.artworkId ||
          draft.sha256 != digest ||
          draft.sizeBytes != source.size) {
        throw const FormatException('Unexpected spatial draft identity');
      }
      setState(() {
        _draft = draft;
        _phase = _UploadPhase.sending;
      });
      while (!draft.ready && draft.receivedBytes < source.size) {
        final bytes =
            await _read(source, draft.receivedBytes, draft.chunkSizeBytes);
        draft = await _api.uploadSpatialDraftChunk(draft: draft, bytes: bytes);
        if (!_stillOwn()) return;
        setState(() => _draft = draft);
      }
      if (!draft.ready) throw const FormatException('Spatial draft not ready');
    } on _UploadPaused {
      // A completed chunk remains part of the resumable private draft. A pause
      // that came from another account's session has already asked for the
      // draft to be read again (see _stillOwn).
    } catch (_) {
      if (!_stillOwn()) return;
      _setProblem(_UploadProblem.failed);
    } finally {
      if (mounted) setState(() => _phase = _UploadPhase.idle);
    }
  }

  Future<void> _remove() async {
    final draft = _draft;
    if (draft == null || !_stillOwn()) return;
    final l10n = AppLocalizations.of(context)!;
    final confirmed = await showAccountDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: KubusWholeWords(child: Text(l10n.spatialDraftUploadRemoveTitle)),
        content: Text(l10n.spatialDraftUploadRemoveBody),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: Text(l10n.commonCancel),
          ),
          TextButton(
            style: kubusDestructiveStyle(context, filled: false),
            onPressed: () => Navigator.of(context).pop(true),
            child: Text(l10n.commonRemove),
          ),
        ],
      ),
    );
    if (confirmed != true || !_stillOwn()) return;
    setState(() => _phase = _UploadPhase.removing);
    try {
      await _api.deleteSpatialUploadDraft(draft);
      if (!_stillOwn()) return;
      setState(() {
        _draft = null;
        _problem = null;
      });
    } catch (_) {
      if (!_stillOwn()) return;
      _setProblem(_UploadProblem.failed);
    } finally {
      if (mounted) setState(() => _phase = _UploadPhase.idle);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    context.watch<ProfileProvider?>();
    if (!_readable) {
      return Scaffold(
        appBar: AppBar(title: Text(l10n.spatialDraftUploadTitle)),
        body: Center(child: Text(l10n.spatialAccountSignInRequired)),
      );
    }
    final draft = _draft;
    final busy = _phase != _UploadPhase.idle;
    final progress =
        draft == null ? null : draft.receivedBytes / draft.sizeBytes;
    final status = switch (_phase) {
      _UploadPhase.loading => l10n.spatialDraftUploadLoading,
      _UploadPhase.checking => l10n.spatialDraftUploadChecking,
      _UploadPhase.sending => l10n.spatialDraftUploadSending,
      _ => draft == null
          ? null
          : draft.ready
              ? l10n.spatialDraftUploadReady
              : l10n.spatialDraftUploadIncomplete,
    };
    final problem = switch (_problem) {
      _UploadProblem.unavailable => l10n.spatialDraftUploadUnavailable,
      _UploadProblem.failed => l10n.spatialDraftUploadFailed,
      _UploadProblem.unsupported => l10n.spatialDraftUploadUnsupported,
      _UploadProblem.tooLarge => l10n.spatialDraftUploadTooLarge,
      _UploadProblem.differentFile => l10n.spatialDraftUploadDifferentFile,
      null => null,
    };

    return Scaffold(
      appBar: AppBar(title: Text(l10n.spatialDraftUploadTitle)),
      body: SafeArea(
        child: Align(
          alignment: Alignment.topCenter,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 720),
            child: ListView(
              padding: const EdgeInsets.all(KubusSpacing.lg),
              children: [
                DetailCard(
                  padding: const EdgeInsets.all(KubusSpacing.lg),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        l10n.spatialDraftUploadPrivateTitle,
                        style: Theme.of(context).textTheme.titleLarge,
                      ),
                      const SizedBox(height: KubusSpacing.sm),
                      Text(l10n.spatialDraftUploadIntro),
                      const SizedBox(height: KubusSpacing.sm),
                      Text(l10n.spatialDraftUploadFormats),
                      if (draft != null) ...[
                        const SizedBox(height: KubusSpacing.lg),
                        Text(draft.fileName,
                            style: Theme.of(context).textTheme.titleMedium),
                        const SizedBox(height: KubusSpacing.sm),
                        InlineLoading(
                            height: 4, progress: progress, animate: false),
                      ],
                      if (status != null) ...[
                        const SizedBox(height: KubusSpacing.sm),
                        Semantics(liveRegion: true, child: Text(status)),
                      ],
                      if (problem != null) ...[
                        const SizedBox(height: KubusSpacing.sm),
                        Semantics(
                          liveRegion: true,
                          child: Text(
                            problem,
                            style: TextStyle(
                                color: Theme.of(context).colorScheme.error),
                          ),
                        ),
                      ],
                      const SizedBox(height: KubusSpacing.lg),
                      Wrap(
                        spacing: KubusSpacing.sm,
                        runSpacing: KubusSpacing.sm,
                        children: [
                          if (_phase == _UploadPhase.checking ||
                              _phase == _UploadPhase.sending)
                            OutlinedButton(
                              onPressed: _pauseRequested
                                  ? null
                                  : () =>
                                      setState(() => _pauseRequested = true),
                              child: Text(l10n.spatialDraftUploadPause),
                            ),
                          if (_loaded && draft?.ready != true)
                            FilledButton.icon(
                              onPressed: busy ? null : _upload,
                              icon: const Icon(Icons.upload_file_outlined),
                              label: Text(draft == null
                                  ? l10n.spatialDraftUploadChoose
                                  : l10n.spatialDraftUploadResume),
                            ),
                          if (!_loaded && !busy)
                            OutlinedButton(
                              onPressed: busy ? null : _load,
                              child: Text(l10n.commonRetry),
                            ),
                          if (draft?.ready == true)
                            FilledButton(
                              onPressed: busy
                                  ? null
                                  : () async {
                                      await Navigator.of(context).push(
                                        MaterialPageRoute<void>(
                                          builder: (_) =>
                                              ArtworkSpatialReviewScreen(
                                                  draft: draft!,
                                                  accountKey: _accountKey,
                                                  posterUrl: widget.posterUrl),
                                        ),
                                      );
                                      await _load();
                                    },
                              child: Text(l10n.spatialReviewTitle),
                            ),
                          if (draft != null)
                            TextButton(
                              onPressed: busy ? null : _remove,
                              child: Text(l10n.spatialDraftUploadRemoveTitle),
                            ),
                        ],
                      ),
                    ],
                  ),
                ),
                if (_sourceIntakeAvailable) ...[
                  const SizedBox(height: KubusSpacing.md),
                  Align(
                    alignment: AlignmentDirectional.centerStart,
                    child: OutlinedButton.icon(
                      icon: const Icon(Icons.photo_library_outlined),
                      onPressed: busy
                          ? null
                          : () => Navigator.of(context)
                                  .push(MaterialPageRoute<void>(
                                builder: (_) => ArtworkSpatialSourceScreen(
                                    artworkId: widget.artworkId,
                                    accountKey: _accountKey,
                                    posterUrl: widget.posterUrl),
                              )),
                      label: Text(l10n.spatialSourceTitle),
                    ),
                  ),
                ],
                const SizedBox(height: KubusSpacing.md),
                KubusFamilyBrandText(l10n.spatialPilotNodeExplanation),
                Align(
                  alignment: AlignmentDirectional.centerStart,
                  child: TextButton(
                    onPressed: () =>
                        Navigator.of(context).push(MaterialPageRoute<void>(
                      builder: (_) => const AvailabilityNodeOperatorScreen(),
                    )),
                    child: KubusFamilyBrandText(l10n.availabilityNodeTitle),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
