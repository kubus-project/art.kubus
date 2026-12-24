import 'dart:async';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:crypto/crypto.dart' as crypto;
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../l10n/app_localizations.dart';
import '../../models/spatial_source_intake.dart';
import '../../providers/profile_provider.dart';
import '../../services/backend_api_service.dart';
import '../../services/spatial_upload_source.dart';
import '../../utils/design_tokens.dart';
import '../../widgets/common/kubus_family_brand.dart';
import '../../widgets/inline_loading.dart';
import '../../widgets/spatial/spatial_account_rebuild.dart';
import 'artwork_spatial_mask_review_screen.dart';
import 'artwork_spatial_review_screen.dart';
import '../../widgets/common/kubus_whole_words.dart';
import '../../widgets/glass_components.dart';

class ArtworkSpatialSourceScreen extends StatefulWidget {
  const ArtworkSpatialSourceScreen({
    required this.artworkId,
    required this.accountKey,
    this.posterUrl,
    this.pickMedia = pickSpatialSourceMedia,
    super.key,
  });

  final String artworkId;

  /// The account the opening screen belongs to, passed by that screen. The
  /// screen is bound to it, not to whoever holds the session when its route is
  /// built, and the review it opens takes the same account.
  final String accountKey;

  /// The artwork's poster, handed on to the review screen.
  final String? posterUrl;

  /// Chooses the source files. The platform picker unless a test supplies one.
  @visibleForTesting
  final Future<List<SpatialUploadSource>> Function() pickMedia;

  @override
  State<ArtworkSpatialSourceScreen> createState() =>
      _ArtworkSpatialSourceScreenState();
}

class _ArtworkSpatialSourceScreenState extends State<ArtworkSpatialSourceScreen>
    with
        SpatialAccountRebuild<ArtworkSpatialSourceScreen>,
        WidgetsBindingObserver {
  final _api = BackendApiService();
  // Bound to the account the opening screen belongs to, not the session epoch:
  // a same-account token refresh during an upload must not stop the upload.
  late final String _accountKey = widget.accountKey;
  SpatialSourceIntake? _intake;
  SpatialReconstructionStatus? _status;
  Timer? _poll;
  DialogRoute<bool>? _deleteDialog;
  final _progress = <String, SpatialSourceFile>{};
  bool _accepted = false;
  bool _busy = false;
  bool _paused = false;
  bool _transferring = false;
  bool _refreshFailed = false;
  bool _actionFailed = false;
  bool _routeCurrent = false;
  bool _foreground = true;
  bool _overLimit = false;

  /// Whether requests may be sent and their answers shown. While another
  /// account's switch is being stored, the live token still belongs to the
  /// other account, and a request sent then would carry that token. That holds
  /// for the writes as much as for the reads: a workspace, a file or an attempt
  /// started then would be made under the other account's token. See the mask
  /// review.
  bool get _readable =>
      mounted &&
      _api.isSessionOfAccount(_accountKey) &&
      _api.authAccountKey == _accountKey;

  /// A refresh is owed when this route becomes readable and visible again.
  bool _readDue = false;
  String get _artwork => widget.artworkId;
  SpatialReconstruction? get _attempt => _status?.reconstruction;
  bool get _locked => _attempt?.active == true;

  bool get _canRefresh => _readable && _routeCurrent && _foreground;

  @override
  void initState() {
    super.initState();
    final binding = WidgetsBinding.instance;
    final lifecycle = binding.lifecycleState;
    _foreground = lifecycle == null || lifecycle == AppLifecycleState.resumed;
    binding.addObserver(this);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final current = ModalRoute.isCurrentOf(context) ?? true;
    if (_routeCurrent == current) return;
    _routeCurrent = current;
    _visibilityChanged();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    final foreground = state == AppLifecycleState.resumed;
    if (_foreground == foreground) return;
    _foreground = foreground;
    _visibilityChanged();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _poll?.cancel();
    super.dispose();
  }

  void _visibilityChanged() {
    _poll?.cancel();
    _readDue = true;
    if (_canRefresh && !_busy) unawaited(_refresh());
  }

  // Follow an active attempt only while the artist can see this route.
  void _schedulePoll() {
    _poll?.cancel();
    if (_locked && _canRefresh && !_busy) {
      _poll = Timer(const Duration(seconds: 10), _refresh);
    }
  }

  @override
  void onAccountIdentityChanged() {
    final dialog = _deleteDialog;
    if (!_readable && dialog != null && dialog.isActive) {
      // The confirmation is on its own route and can show a private filename.
      // Remove that route so the name is gone without waiting for an exit animation.
      dialog.navigator?.removeRoute(dialog, false);
    }
    if (_readDue && _canRefresh && !_busy) {
      unawaited(_refresh());
    } else {
      _schedulePoll();
    }
  }

  Future<void> _refresh() async {
    if (!_canRefresh || _busy) {
      _readDue = true;
      return;
    }
    _poll?.cancel();
    _readDue = false;
    setState(() => _busy = true);
    try {
      final intake = await _api.getSpatialSourceIntake(_artwork);
      if (!_canRefresh) {
        _readDue = true;
        return;
      }
      final status =
          intake == null ? null : await _api.getSpatialReconstruction(_artwork);
      if (!_canRefresh) {
        _readDue = true;
        return;
      }
      setState(() {
        _intake = intake;
        _status = status;
        _refreshFailed = false;
        _accepted = intake?.workspaceId != null;
        _progress
          ..clear()
          ..addEntries((intake?.files ?? const [])
              .map((file) => MapEntry(file.id, file)));
      });
    } catch (_) {
      if (_canRefresh) {
        setState(() => _refreshFailed = true);
      } else {
        _readDue = true;
      }
    } finally {
      _endBusy();
      if (_readDue && _canRefresh) {
        unawaited(_refresh());
      } else {
        _schedulePoll();
      }
    }
  }

  // The busy flag is the screen's own, so it is cleared whatever the session
  // has become. A read or a send that ends while another account is signed in
  // would otherwise leave the flag set, and a superseded switch would return
  // the screen with its actions disabled.
  void _endBusy() {
    if (mounted && _busy) setState(() => _busy = false);
  }

  Future<void> _startReconstruction() async {
    final intake = _intake;
    final workspaceId = intake?.workspaceId;
    final revision = intake?.revision;
    if (!_readable || _busy || workspaceId == null || revision == null) {
      return;
    }
    setState(() {
      _busy = true;
      _actionFailed = false;
    });
    try {
      await _api.startSpatialReconstruction(_artwork, workspaceId, revision);
    } catch (_) {
      if (_readable) setState(() => _actionFailed = true);
    } finally {
      _endBusy();
      await _refresh();
    }
  }

  Future<void> _cancelReconstruction() async {
    final attempt = _attempt;
    if (!_readable || _busy || attempt == null) return;
    setState(() {
      _busy = true;
      _actionFailed = false;
    });
    try {
      await _api.cancelSpatialReconstruction(_artwork, attempt.id);
    } catch (_) {
      if (_readable) setState(() => _actionFailed = true);
    } finally {
      _endBusy();
      await _refresh();
    }
  }

  Future<void> _openCandidate() async {
    final attempt = _attempt;
    if (!_readable || _busy || attempt == null) return;
    setState(() {
      _busy = true;
      _actionFailed = false;
    });
    try {
      final draft =
          await _api.getSpatialReconstructionCandidate(_artwork, attempt.id);
      if (!mounted || !_canRefresh) return;
      unawaited(Navigator.of(context).push(MaterialPageRoute<void>(
          builder: (_) => ArtworkSpatialReviewScreen(
              draft: draft,
              accountKey: _accountKey,
              reconstructionId: attempt.id,
              posterUrl: widget.posterUrl))));
    } catch (_) {
      if (_readable) setState(() => _actionFailed = true);
    } finally {
      _endBusy();
      if (_readDue && _canRefresh) unawaited(_refresh());
    }
  }

  // The blurred areas are checked on their own screen; the status is read again
  // when the artist comes back, so the attempt card shows what was sent.
  Future<void> _openMaskReview() async {
    final attempt = _attempt;
    if (!_readable || _busy || attempt == null) return;
    // The review belongs to the account this screen belongs to. It is passed
    // on, because the review reads the live session when it is built.
    setState(() => _actionFailed = false);
    await Navigator.of(context).push<bool>(MaterialPageRoute<bool>(
        builder: (_) => ArtworkSpatialMaskReviewScreen(
              reconstructionId: attempt.id,
              accountKey: _accountKey,
            )));
  }

  String _statusText(AppLocalizations l10n, SpatialReconstruction attempt) {
    if (attempt.cancelRequested && attempt.active) {
      return l10n.spatialReconstructionCancelling;
    }
    if (attempt.maskReviewAwaitingDecision) {
      return l10n.spatialMaskReviewAwaiting;
    }
    if (attempt.state == 'failed' && attempt.maskReviewProblem) {
      return _maskReviewProblemText(l10n, attempt.problemCode);
    }
    // An attempt with a review never refuses a file for a face: its areas are
    // reviewed instead. A face code on such an attempt says the faces could not
    // be confirmed as covered, because there is no file to remove or replace.
    // The remove-or-replace advice is only for an attempt that has no review,
    // whatever this deployment requires. The test is the attempt's own review,
    // not the deployment flag, so the advice and the file marks agree. The
    // backend stores a face code as needs_more_views (the Node service's
    // NEEDS_MORE_VIEWS set), so that state is named here as well as failed, as
    // the branch below does.
    if (attempt.faceReviewRequired &&
        attempt.maskReview.hasReview &&
        (attempt.state == 'needs_more_views' || attempt.state == 'failed')) {
      return l10n.spatialMaskReviewFaceUnconfirmed;
    }
    if (attempt.faceReviewRequired &&
        !attempt.maskReview.hasReview &&
        (attempt.state == 'needs_more_views' || attempt.state == 'failed')) {
      return l10n.spatialReconstructionFaceReview;
    }
    return switch (attempt.state) {
      'queued' => l10n.spatialReconstructionQueued,
      'preparing' => l10n.spatialReconstructionPreparing,
      'waiting_for_node' => l10n.spatialReconstructionWaiting,
      'processing' => l10n.spatialReconstructionProcessing,
      'importing' => l10n.spatialReconstructionImporting,
      'ready' => l10n.spatialReconstructionReady,
      'needs_more_views' =>
        attempt.usableViews != null && attempt.requiredViews != null
            ? l10n.spatialReconstructionNeedsViews(
                attempt.usableViews!, attempt.requiredViews!)
            : l10n.spatialReconstructionNeedsViewsGeneric,
      'cancelled' => l10n.spatialReconstructionCancelled,
      _ => l10n.spatialReconstructionFailed,
    };
  }

  String _maskReviewProblemText(AppLocalizations l10n, String? code) =>
      switch (code) {
        'mask_review_expired' => l10n.spatialMaskReviewExpired,
        'mask_review_unsupported' => l10n.spatialMaskReviewUnsupported,
        'mask_review_incomplete' => l10n.spatialMaskReviewIncomplete,
        'mask_review_invalid' => l10n.spatialMaskReviewInvalid,
        'mask_review_too_many_regions' => l10n.spatialMaskReviewTooManyRegions,
        // The whole set is over a size limit, so the artist sends fewer photos.
        'mask_review_too_large' => l10n.spatialMaskReviewTooLarge,
        'face_masking_failed' => l10n.spatialFaceMaskingFailed,
        _ => l10n.spatialMaskReviewFailed,
      };

  List<Widget> _reconstructionSection(
      AppLocalizations l10n, List<SpatialSourceFile> files) {
    final status = _status;
    if (status == null) return const [];
    final attempt = _attempt;
    if (!status.remoteProcessingEnabled && attempt == null) {
      return [Text(l10n.spatialSourceProcessingPaused)];
    }
    final ready = files.isNotEmpty &&
        files.every((file) => file.ready) &&
        _intake?.workspaceId != null;
    final retry = attempt != null && !attempt.active;
    final canStart =
        status.remoteProcessingEnabled && (attempt == null || retry);
    final running = attempt != null && attempt.active;
    return [
      if (!status.remoteProcessingEnabled && !running)
        Text(l10n.spatialSourceProcessingPaused),
      if (attempt != null)
        Semantics(
            liveRegion: true,
            child: KubusFamilyBrandText(_statusText(l10n, attempt))),
      // While the artist decides, the attempt waits; a spinner would say it moves.
      if (running &&
          !attempt.cancelRequested &&
          !attempt.maskReviewAwaitingDecision)
        const InlineLoading(height: 4),
      if (canStart) ...[
        if (attempt != null) const SizedBox(height: KubusSpacing.xs),
        KubusFamilyBrandText(l10n.spatialReconstructionFree),
        const SizedBox(height: KubusSpacing.xs),
        KubusFamilyBrandText(
          l10n.spatialReconstructionFreeDetail,
          style: Theme.of(context).textTheme.bodySmall,
        ),
      ],
      const SizedBox(height: KubusSpacing.sm),
      Wrap(spacing: KubusSpacing.sm, runSpacing: KubusSpacing.sm, children: [
        if (attempt != null && attempt.maskReviewAwaitingDecision)
          FilledButton.icon(
              onPressed: _busy ? null : _openMaskReview,
              icon: const Icon(Icons.blur_on),
              label: Text(l10n.spatialMaskReviewOpen)),
        if (canStart)
          FilledButton.icon(
              onPressed: ready && !_busy && !_transferring
                  ? _startReconstruction
                  : null,
              icon: const Icon(Icons.view_in_ar_outlined),
              label: Text(attempt?.state == 'needs_more_views' &&
                      !attempt!.faceReviewRequired
                  ? l10n.spatialReconstructionAddViews
                  : attempt == null || attempt.state == 'ready'
                      ? l10n.spatialReconstructionStart
                      : l10n.commonRetry)),
        if (running && !attempt.cancelRequested)
          OutlinedButton(
              onPressed: _busy ? null : _cancelReconstruction,
              child: Text(l10n.spatialReconstructionCancel)),
        if (attempt?.state == 'ready' && attempt?.candidateDraftId != null)
          FilledButton.tonal(
              onPressed: _busy ? null : _openCandidate,
              child: Text(l10n.spatialReconstructionOpen)),
      ]),
      if (_locked) Text(l10n.spatialSourceLocked),
      Text(l10n.spatialSourceRetention),
    ];
  }

  // Whether a file is marked for removal or replacement because of a face. An
  // attempt with a review blurs and reviews a face, and never removes the file,
  // so the face reason does not mark it. This is the same test as the attempt's
  // advice in _statusText, so a mark is never shown without the advice that
  // names it. The Node still attaches that reason on some failure paths, and the
  // file then reads as its usability says.
  bool _isFaceReviewFile(SpatialSourceFeedback? feedback) =>
      feedback != null &&
      feedback.faceReview &&
      !(_attempt?.maskReview.hasReview ?? false);

  // Usable-view counts from the latest attempt, so the artist can see what to reshoot.
  String _fileFeedback(AppLocalizations l10n, SpatialSourceFile file) {
    final feedback = _attempt?.inputs[file.id];
    if (feedback == null) return l10n.spatialSourceVerified;
    if (_isFaceReviewFile(feedback)) return l10n.spatialSourceFaceReview;
    if (!feedback.usable) return l10n.spatialSourceNotUsable;
    return l10n.spatialSourceUsableViews(feedback.usableViews ?? 0);
  }

  Widget _fileFeedbackLine(AppLocalizations l10n, SpatialSourceFile file) {
    final text = Text(_fileFeedback(l10n, file));
    if (!_isFaceReviewFile(_attempt?.inputs[file.id])) return text;
    // Not colour alone: an icon and a spoken label say what to do with the file.
    return Semantics(
        label: l10n.spatialSourceFaceReviewSemantics(file.name),
        excludeSemantics: true,
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          const Icon(Icons.face_retouching_off, size: 16),
          const SizedBox(width: KubusSpacing.xs),
          Flexible(child: text),
        ]));
  }

  Future<Uint8List> _read(
      SpatialUploadSource source, int offset, int chunkSize) async {
    if (!_readable || _paused) throw StateError('Source upload paused');
    final end = math.min(source.size, offset + chunkSize);
    final bytes = await source.read(offset, end);
    if (!_readable || _paused || bytes.length != end - offset) {
      throw StateError('Source upload interrupted');
    }
    return bytes;
  }

  Stream<List<int>> _digestInput(
      SpatialUploadSource source, int chunkSize) async* {
    for (var offset = 0; offset < source.size; offset += chunkSize) {
      yield await _read(source, offset, chunkSize);
    }
  }

  Future<void> _choose() async {
    final intake = _intake;
    if (!_readable || _busy || !_accepted || intake == null) return;
    setState(() {
      _busy = true;
      _paused = _actionFailed = _overLimit = false;
    });
    try {
      final files = await widget.pickMedia();
      if (!_readable || files.isEmpty) return;
      if (files.length > intake.maxFiles ||
          files.any((file) => file.size <= 0) ||
          files.fold<int>(0, (total, file) => total + file.size) >
              intake.maxBytes) {
        setState(() => _overLimit = true);
        return;
      }
      final workspace = intake.workspaceId ??
          await _api.startSpatialSourceWorkspace(_artwork);
      if (!_readable) return;
      setState(() => _transferring = true);
      for (final source in files) {
        if (!_readable || _paused) break;
        final format = source.format == 'jpg' ? 'jpeg' : source.format;
        final sha = (await crypto.sha256
                .bind(_digestInput(source, intake.chunkSize))
                .first)
            .toString();
        if (!_readable || _paused) break;
        var file = await _api.stageSpatialSourceFile(_artwork, workspace,
            fileName: source.name,
            size: source.size,
            format: format,
            sha256: sha);
        if (!_readable || _paused) break;
        if (file.sha256 != sha ||
            file.size != source.size ||
            file.received < 0 ||
            file.received > file.size) {
          throw const FormatException('Unexpected spatial source upload');
        }
        setState(() => _progress[file.id] = file);
        while (!file.ready && _readable && !_paused) {
          final bytes = await _read(source, file.received, intake.chunkSize);
          file = await _api.appendSpatialSourceFile(
              _artwork, workspace, file, bytes);
          if (_readable) setState(() => _progress[file.id] = file);
        }
      }
    } catch (_) {
      if (_readable && !_paused) setState(() => _actionFailed = true);
    } finally {
      // The transfer flag and the busy flag are the screen's own: both are
      // cleared whatever the session has become, as _endBusy explains.
      _endBusy();
      if (mounted) setState(() => _transferring = false);
      await _refresh();
    }
  }

  Future<void> _delete({SpatialSourceFile? file}) async {
    final workspaceId = _intake?.workspaceId;
    if (!_readable || _busy || workspaceId == null) return;
    final l10n = AppLocalizations.of(context)!;
    setState(() => _busy = true);
    try {
      final navigator = Navigator.of(context, rootNavigator: true);
      final confirmation = DialogRoute<bool>(
        context: context,
        themes: InheritedTheme.capture(from: context, to: navigator.context),
        traversalEdgeBehavior: TraversalEdgeBehavior.closedLoop,
        barrierColor: DialogTheme.of(context).barrierColor ??
            Theme.of(context).dialogTheme.barrierColor ??
            Colors.black54,
        builder: (context) {
          if (!_readable) return const SizedBox.shrink();
          return AlertDialog(
            title: KubusWholeWords(child: Text(l10n.spatialSourceDelete)),
            content: Text(file?.name ?? l10n.spatialSourceDeleteConfirmation),
            actions: [
              TextButton(
                  onPressed: () => Navigator.of(context).pop(false),
                  child: Text(l10n.commonCancel)),
              FilledButton(
                  style: kubusDestructiveStyle(context),
                  onPressed: () => Navigator.of(context).pop(true),
                  child: Text(l10n.spatialSourceDelete)),
            ],
          );
        },
      );
      _deleteDialog = confirmation;
      final confirm = await navigator.push(confirmation);
      if (confirm != true || !_readable) return;
      setState(() => _actionFailed = false);
      await _api.deleteSpatialSourceWorkspace(_artwork, workspaceId,
          fileId: file?.id);
    } catch (_) {
      if (_readable) setState(() => _actionFailed = true);
    } finally {
      _deleteDialog = null;
      _endBusy();
      await _refresh();
    }
  }

  @override
  Widget build(BuildContext context) {
    context.watch<ProfileProvider?>();
    final l10n = AppLocalizations.of(context)!;
    final intake = _intake;
    final files = _progress.values.toList()
      ..sort((left, right) => left.name.compareTo(right.name));
    return Scaffold(
      appBar: AppBar(title: Text(l10n.spatialSourceTitle)),
      body: !_readable
          ? Center(child: Text(l10n.spatialAccountSignInRequired))
          : ListView(padding: const EdgeInsets.all(KubusSpacing.lg), children: [
              Text(l10n.spatialSourceFormats),
              const SizedBox(height: KubusSpacing.sm),
              ..._reconstructionSection(l10n, files),
              const SizedBox(height: KubusSpacing.md),
              if (intake != null && intake.workspaceId == null)
                CheckboxListTile(
                  contentPadding: EdgeInsets.zero,
                  value: _accepted,
                  onChanged: _busy
                      ? null
                      : (value) => setState(() => _accepted = value == true),
                  title: KubusFamilyBrandText(
                      l10n.spatialSourceProviderDisclosure),
                ),
              if (_busy) const InlineLoading(height: 4),
              if (_refreshFailed || _actionFailed || _overLimit)
                Semantics(
                    liveRegion: true,
                    child: Text(_overLimit
                        ? l10n.spatialSourceTooLarge
                        : l10n.spatialDraftUploadFailed)),
              Wrap(
                  spacing: KubusSpacing.sm,
                  runSpacing: KubusSpacing.sm,
                  children: [
                    if (intake != null)
                      FilledButton.icon(
                          onPressed:
                              _accepted && !_busy && !_locked ? _choose : null,
                          icon: const Icon(Icons.upload_file_outlined),
                          label: Text(l10n.spatialSourceChoose)),
                    if (_transferring)
                      OutlinedButton(
                          onPressed: _paused
                              ? null
                              : () => setState(() => _paused = true),
                          child: Text(l10n.spatialDraftUploadPause)),
                    if (intake?.workspaceId != null)
                      TextButton(
                          onPressed: _busy || _locked ? null : _delete,
                          child: Text(l10n.spatialSourceDelete)),
                    if (intake == null && !_busy)
                      TextButton(
                          onPressed: _refresh, child: Text(l10n.commonRetry)),
                  ]),
              for (final file in files)
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  title: Text(file.name),
                  subtitle: !file.ready
                      ? InlineLoading(
                          height: 4,
                          progress: file.received / file.size,
                          animate: false)
                      : _fileFeedbackLine(l10n, file),
                  trailing: IconButton(
                      tooltip: l10n.spatialSourceDeleteFile,
                      icon: const Icon(Icons.delete_outline),
                      onPressed:
                          _busy || _locked ? null : () => _delete(file: file)),
                ),
            ]),
    );
  }
}
