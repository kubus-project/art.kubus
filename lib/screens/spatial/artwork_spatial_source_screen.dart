import 'dart:async';
import 'dart:convert';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:crypto/crypto.dart' as crypto;
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../config/config.dart';
import '../../l10n/app_localizations.dart';
import '../../models/spatial_source_intake.dart';
import '../../providers/artwork_provider.dart';
import '../../providers/profile_provider.dart';
import '../../services/backend_api_service.dart';
import '../../services/spatial_upload_source.dart';
import '../../utils/kubus_color_roles.dart';
import '../../utils/kubus_family_tokens.dart';
import '../../utils/spatial_review_action.dart';
import '../../widgets/common/kubus_family_brand.dart';
import '../../widgets/common/kubus_check_square.dart';
import '../../widgets/inline_loading.dart';
import '../../widgets/home/home_parts.dart';
import '../../widgets/kubus_button.dart';
import '../../widgets/navigation/kubus_page.dart';
import '../../widgets/navigation/kubus_place.dart';
import '../../widgets/spatial/spatial_account_rebuild.dart';
import 'artwork_spatial_mask_review_screen.dart';
import 'artwork_spatial_review_screen.dart';
import '../../widgets/common/kubus_whole_words.dart';
import '../../widgets/glass_components.dart';
import '../../widgets/common/kubus_stock_icon.dart';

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
  Map<String, dynamic>? _candidateSubmission;
  String? _candidateSubmissionDraftId;
  SpatialProcessingOffer? _processingOffer;
  String? _processingOfferContextKey;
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
  bool _processingUnavailable = false;
  bool _processingPermissionAccepted = false;
  bool _processingPermissionChanged = false;
  int _processingPermissionGeneration = 0;
  ModalRoute<dynamic>? _route;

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

  bool get _canRefresh =>
      _readable && (_route?.isCurrent ?? _routeCurrent) && _foreground;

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
    _route = ModalRoute.of(context);
    final current = _route?.isCurrent ?? true;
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
    if (!_readable) {
      _readDue = true;
      _discardProcessingPermission();
      _candidateSubmission = null;
      _candidateSubmissionDraftId = null;
    }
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
      if (_candidateSubmissionDraftId !=
          status?.reconstruction?.candidateDraftId) {
        _candidateSubmission = null;
        _candidateSubmissionDraftId = null;
      }

      final permissionKey = _processingPermissionKey(intake);
      if (permissionKey != _processingOfferContextKey) {
        setState(() {
          _discardProcessingPermission(
              clearChanged: !_processingPermissionChanged);
          _intake = intake;
          _status = status;
          _refreshFailed = false;
          _progress
            ..clear()
            ..addEntries((intake?.files ?? const [])
                .map((file) => MapEntry(file.id, file)));
        });
      }

      if (status?.remoteProcessingEnabled != true &&
          (_processingOffer != null || _processingPermissionAccepted)) {
        setState(_discardProcessingPermission);
      }

      final canReadOffer =
          permissionKey != null && status?.reconstruction?.active != true;
      if (canReadOffer &&
          (_processingOffer == null ||
              _processingOfferContextKey != permissionKey)) {
        final generation = _processingPermissionGeneration;
        try {
          final workspaceId = intake!.workspaceId!;
          final offer =
              await _api.getSpatialProcessingOffer(_artwork, workspaceId);
          if (!_canRefresh || generation != _processingPermissionGeneration) {
            _readDue = true;
            return;
          }
          if (offer.sourceRevision != intake.revision) {
            throw const FormatException('Stale spatial processing offer');
          }
          setState(() {
            _processingOffer = offer;
            _processingOfferContextKey = permissionKey;
            _processingUnavailable = false;
          });
        } on BackendApiRequestException catch (error) {
          if (!_canRefresh || generation != _processingPermissionGeneration) {
            _readDue = true;
            return;
          }
          if (!_isProcessingUnavailable(error)) rethrow;
          setState(() {
            _discardProcessingPermission();
            _processingUnavailable = true;
          });
        }
      }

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

  String? _processingPermissionKey(SpatialSourceIntake? intake) {
    final workspaceId = intake?.workspaceId;
    final revision = intake?.revision;
    final files = intake?.files ?? const <SpatialSourceFile>[];
    if (!_readable ||
        workspaceId == null ||
        revision == null ||
        files.isEmpty ||
        files.any((file) => !file.ready)) {
      return null;
    }
    final ordered = List<SpatialSourceFile>.of(files)
      ..sort((left, right) => left.id.compareTo(right.id));
    return jsonEncode({
      'account': _accountKey,
      'workspace': workspaceId,
      'revision': revision,
      'files': [
        for (final file in ordered)
          [file.id, file.size, file.sha256, file.received],
      ],
    });
  }

  void _discardProcessingPermission({bool clearChanged = true}) {
    _processingPermissionGeneration++;
    _processingOffer = null;
    _processingOfferContextKey = null;
    _processingPermissionAccepted = false;
    if (clearChanged) _processingPermissionChanged = false;
    _processingUnavailable = false;
  }

  bool _isProcessingUnavailable(BackendApiRequestException error) {
    if (error.statusCode != 503) return false;
    final code = _spatialErrorCode(error);
    return code == 'SPATIAL_PROCESSING_OPERATOR_INVALID' ||
        code == 'SPATIAL_REMOTE_PROCESSING_DISABLED';
  }

  bool _isProcessingPermissionRequired(BackendApiRequestException error) =>
      error.statusCode == 422 &&
      _spatialErrorCode(error) == 'SPATIAL_PROCESSING_PERMISSION_REQUIRED';

  String? _spatialErrorCode(BackendApiRequestException error) {
    try {
      final decoded = jsonDecode(error.body ?? '');
      if (decoded is String) return decoded;
      if (decoded is! Map<String, dynamic>) return null;
      final response = decoded;
      final detail = response['error'];
      final data = response['data'];
      final code = response['code'] ??
          response['errorCode'] ??
          (detail is Map<String, dynamic>
              ? detail['code']
              : detail is String
                  ? detail
                  : null) ??
          (data is Map<String, dynamic> ? data['code'] : null);
      return code is String ? code : null;
    } on Object {
      return null;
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
    final offer = _processingOffer;
    if (!_readable ||
        _busy ||
        workspaceId == null ||
        revision == null ||
        offer == null ||
        !_processingPermissionAccepted ||
        _processingOfferContextKey != _processingPermissionKey(intake)) {
      return;
    }
    setState(() {
      _busy = true;
      _actionFailed = false;
    });
    try {
      await _api.startSpatialReconstruction(
          _artwork, workspaceId, revision, offer);
    } on BackendApiRequestException catch (error) {
      if (_readable && _isProcessingPermissionRequired(error)) {
        setState(() {
          _discardProcessingPermission();
          _processingPermissionChanged = true;
          _actionFailed = false;
        });
      } else if (_readable) {
        setState(() => _actionFailed = true);
      }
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
              posterUrl: widget.posterUrl,
              onSubmissionRead: (submission) {
                if (!mounted ||
                    !_readable ||
                    _attempt?.candidateDraftId != draft.id) {
                  return;
                }
                setState(() {
                  _candidateSubmission = submission;
                  _candidateSubmissionDraftId = draft.id;
                });
              }))));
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
        child: LayoutBuilder(
          builder: (context, constraints) => Wrap(
            spacing: KubusSpace.s8,
            runSpacing: KubusSpace.s8,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              const KubusStockIcon(Icons.face_retouching_off, size: 16),
              ConstrainedBox(
                constraints: BoxConstraints(maxWidth: constraints.maxWidth),
                child: text,
              ),
            ],
          ),
        ));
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
      setState(_discardProcessingPermission);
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
    var shouldRefresh = false;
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
          return KubusAlertDialog(
            title: KubusWholeWords(
                child: Text(file == null
                    ? l10n.spatialSourceDelete
                    : l10n.spatialSourceDeleteFileQuestion)),
            content: Text(file?.name ?? l10n.spatialSourceDeleteConfirmation),
            actions: [
              TextButton(
                  onPressed: () => Navigator.of(context).pop(false),
                  child: Text(l10n.commonCancel)),
              FilledButton(
                  style: kubusDestructiveStyle(context),
                  onPressed: () => Navigator.of(context).pop(true),
                  child: Text(file == null
                      ? l10n.spatialSourceDelete
                      : l10n.spatialSourceDeleteFile)),
            ],
          );
        },
      );
      _deleteDialog = confirmation;
      final confirm = await navigator.push(confirmation);
      if (confirm != true || !_readable) return;
      setState(() {
        _busy = true;
        _actionFailed = false;
        _discardProcessingPermission();
      });
      shouldRefresh = true;
      await _api.deleteSpatialSourceWorkspace(_artwork, workspaceId,
          fileId: file?.id);
    } catch (_) {
      if (_readable) setState(() => _actionFailed = true);
    } finally {
      _deleteDialog = null;
      _endBusy();
      if (shouldRefresh) await _refresh();
    }
  }

  Widget _permissionRow({
    Key? key,
    required String label,
    required bool value,
    required bool enabled,
    required ValueChanged<bool> change,
  }) =>
      Semantics(
        key: key,
        container: true,
        checked: value,
        enabled: enabled,
        label: label,
        child: InkWell(
          onTap: enabled ? () => change(!value) : null,
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 55),
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: KubusSpace.s8),
              child: LayoutBuilder(
                builder: (context, constraints) {
                  final labelWidth = math
                      .max(
                        0.0,
                        constraints.maxWidth - 24 - KubusSpace.s13,
                      )
                      .toDouble();
                  return Wrap(
                    spacing: KubusSpace.s13,
                    runSpacing: KubusSpace.s8,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      KubusCheckSquare(value: value, enabled: enabled),
                      ConstrainedBox(
                        constraints: BoxConstraints(maxWidth: labelWidth),
                        child: KubusFamilyBrandText(
                          label,
                          style: KubusFamilyType.of(context).body,
                        ),
                      ),
                    ],
                  );
                },
              ),
            ),
          ),
        ),
      );

  // The reading column can be narrower than a phone beside the page's word, so
  // the row measures its own room and not the window.
  Widget _fileRow(AppLocalizations l10n, SpatialSourceFile file) =>
      LayoutBuilder(
        builder: (context, box) => _fileRowIn(
          l10n,
          file,
          small: box.maxWidth < 400 ||
              MediaQuery.textScalerOf(context).scale(15) > 18,
        ),
      );

  Widget _fileRowIn(
    AppLocalizations l10n,
    SpatialSourceFile file, {
    required bool small,
  }) {
    final colors = KubusFamilyColors.of(context);
    final type = KubusFamilyType.of(context);
    final progress = _progress[file.id] ?? file;
    final Widget detail = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        Text(file.name,
            maxLines: 2, overflow: TextOverflow.ellipsis, style: type.rowTitle),
        const SizedBox(height: KubusSpace.s8),
        if (!file.ready)
          Row(children: [
            Expanded(
              child: InlineLoading(
                height: 4,
                progress: progress.received / progress.size,
                animate: false,
              ),
            ),
            const SizedBox(width: KubusSpace.s8),
            // The bar already says the figure to a screen reader.
            ExcludeSemantics(
              child: Text(
                  '${((progress.received / progress.size) * 100).round()}%',
                  style: type.small),
            ),
          ])
        else
          _fileFeedbackLine(l10n, file),
      ],
    );
    final remove = !_busy && !_locked
        ? HomeLink(
            l10n.spatialSourceDeleteFile,
            () => _delete(file: file),
            destructive: true,
            start: true,
          )
        : null;
    // The square stands on the edge of the column; name and link share the next.
    final stateTile = Container(
      width: KubusSpace.s13,
      height: KubusSpace.s13,
      decoration: BoxDecoration(
        color: file.ready ? colors.active : colors.ground,
        border: Border.all(color: colors.secondary),
      ),
    );
    return Padding(
      padding: const EdgeInsets.only(bottom: KubusSpace.s34),
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 55),
        child: small
            ? Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(crossAxisAlignment: CrossAxisAlignment.center, children: [
                    stateTile,
                    const SizedBox(width: KubusSpace.s13),
                    Expanded(child: detail),
                  ]),
                  if (remove != null)
                    Padding(
                      padding: const EdgeInsetsDirectional.only(
                          start: KubusSpace.s13 * 2),
                      child: remove,
                    ),
                ],
              )
            : Row(
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [
                  stateTile,
                  const SizedBox(width: KubusSpace.s13),
                  Expanded(child: detail),
                  if (remove != null) ...[
                    const SizedBox(width: KubusSpace.s21),
                    remove,
                  ],
                ],
              ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    context.watch<ProfileProvider?>();
    final artwork = context.watch<ArtworkProvider?>()?.getArtworkById(_artwork);
    final l10n = AppLocalizations.of(context)!;
    final type = KubusFamilyType.of(context);
    final intake = _intake;
    final files = _progress.values.toList()
      ..sort((left, right) => left.name.compareTo(right.name));
    final attempt = _attempt;
    final status = _status;
    final remote = status?.remoteProcessingEnabled == true;
    final ready = files.isNotEmpty &&
        files.every((file) => file.ready) &&
        intake?.workspaceId != null;
    final permissionMatches = _processingOffer != null &&
        _processingOfferContextKey == _processingPermissionKey(intake);
    final canStart =
        remote && permissionMatches && (attempt == null || !attempt.active);
    final running = attempt?.active == true;
    final awaitingAreas = attempt?.maskReviewAwaitingDecision == true;
    final candidateReady =
        attempt?.state == 'ready' && attempt?.candidateDraftId != null;
    final wide = MediaQuery.sizeOf(context).width >= 761;

    final side = <Widget>[
      Text(l10n.spatialSourceFormats, style: type.small),
      const SizedBox(height: KubusSpace.s13),
      KubusFamilyBrandText(l10n.spatialSourceRetention, style: type.small),
    ];
    final chooseLabel = files.any((file) => !file.ready)
        ? l10n.spatialDraftUploadResume
        : l10n.spatialSourceChoose;
    // The one filled button is the next step. What else can be done at the same
    // time stays within reach under it: adding files while an attempt can be
    // started or its result opened, and cancelling while areas wait.
    final secondary = <Widget>[
      if (_transferring)
        HomeLink(
          l10n.spatialDraftUploadPause,
          () => setState(() => _paused = true),
          start: true,
        ),
      if (awaitingAreas && !attempt!.cancelRequested && !_busy)
        HomeLink(
          l10n.spatialReconstructionCancel,
          _cancelReconstruction,
          start: true,
        ),
      if ((canStart || candidateReady) && _accepted && !_busy && !_locked)
        HomeLink(chooseLabel, _choose, start: true),
    ];

    Widget content;
    if (!_readable) {
      content = Text(l10n.spatialAccountSignInRequired, style: type.body);
    } else if (_refreshFailed && intake == null) {
      content = HomeMessage(l10n.commonDidNotLoad, retry: _refresh);
    } else if (intake == null && !_busy) {
      content = Text(l10n.spatialDraftUploadUnavailable, style: type.body);
    } else if (intake == null) {
      content = Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(l10n.spatialSourceFormats, style: type.body),
          const SizedBox(height: KubusSpace.s21),
          const InlineLoading(width: 24, height: 24, tileSize: 6),
        ],
      );
    } else {
      final errors = <String>[
        if (_overLimit) l10n.spatialSourceTooLarge,
        if (_actionFailed) l10n.spatialDraftUploadFailed,
      ];
      final mainAction = _transferring
          ? null
          : awaitingAreas
              ? KubusButton(
                  form: true,
                  label: l10n.spatialMaskReviewOpen,
                  onPressed: _busy ? null : _openMaskReview,
                )
              : candidateReady
                  ? KubusButton(
                      form: true,
                      label: spatialReviewCanSubmitAgain(
                              _candidateSubmissionDraftId ==
                                      attempt?.candidateDraftId
                                  ? _candidateSubmission
                                  : null)
                          ? l10n.spatialReviewTitle
                          : l10n.spatialReviewOpen,
                      onPressed: _busy ? null : _openCandidate,
                    )
                  : canStart
                      ? KubusButton(
                          form: true,
                          label: attempt?.state == 'needs_more_views' &&
                                  !attempt!.faceReviewRequired
                              ? l10n.spatialReconstructionAddViews
                              : attempt == null || attempt.state == 'ready'
                                  ? l10n.spatialReconstructionStart
                                  : l10n.commonRetry,
                          onPressed: ready &&
                                  _processingPermissionAccepted &&
                                  !_busy &&
                                  !_transferring
                              ? _startReconstruction
                              : null,
                        )
                      : running && !attempt!.cancelRequested
                          ? KubusButton(
                              form: true,
                              label: l10n.spatialReconstructionCancel,
                              onPressed: _busy ? null : _cancelReconstruction,
                            )
                          : !running && !candidateReady
                              ? KubusButton(
                                  form: true,
                                  label: chooseLabel,
                                  onPressed: _accepted && !_busy && !_locked
                                      ? _choose
                                      : null,
                                )
                              : null;

      content = Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // One missed reading while the work runs hides neither the files nor
          // the way to stop it.
          if (_refreshFailed) ...[
            HomeMessage(l10n.commonDidNotLoad, retry: _refresh),
            const SizedBox(height: KubusSpace.s34),
          ],
          if (attempt != null)
            Semantics(
              liveRegion: true,
              child: KubusFamilyBrandText(
                _statusText(l10n, attempt),
                style: type.body,
              ),
            ),
          if ((!remote || _processingUnavailable) && !running) ...[
            const SizedBox(height: KubusSpace.s13),
            Text(l10n.spatialSourceProcessingPaused, style: type.body),
          ],
          if (_processingPermissionChanged) ...[
            const SizedBox(height: KubusSpace.s13),
            Text(l10n.spatialSourcePermissionChanged, style: type.body),
          ],
          if (running && !attempt!.cancelRequested && !awaitingAreas) ...[
            const SizedBox(height: KubusSpace.s21),
            const InlineLoading(height: 4, animate: false),
          ],
          if (canStart) ...[
            const SizedBox(height: KubusSpace.s34),
            KubusFamilyBrandText(
              l10n.spatialReconstructionFree,
              style: type.subheading,
            ),
            if (!(kIsWeb && !AppConfig.isFeatureEnabled('web3'))) ...[
              const SizedBox(height: KubusSpace.s13),
              KubusFamilyBrandText(
                l10n.spatialReconstructionFreeDetail,
                style: type.body,
              ),
            ],
            const SizedBox(height: KubusSpace.s13),
            _permissionRow(
              key: const Key('spatial-processing-permission'),
              label:
                  l10n.spatialSourcePermission(_processingOffer!.operatorName),
              value: _processingPermissionAccepted,
              enabled: !_busy && !_transferring,
              change: (value) => setState(() {
                _processingPermissionAccepted = value;
                if (value) _processingPermissionChanged = false;
              }),
            ),
          ],
          if (attempt != null && _locked) ...[
            const SizedBox(height: KubusSpace.s21),
            Text(l10n.spatialSourceLocked, style: type.small),
          ],
          if (intake.workspaceId == null) ...[
            const SizedBox(height: KubusSpace.s21),
            _permissionRow(
              key: const Key('spatial-source-disclosure'),
              label: l10n.spatialSourceProviderDisclosure,
              value: _accepted,
              enabled: !_busy,
              change: (value) => setState(() => _accepted = value),
            ),
          ],
          if (files.isNotEmpty) ...[
            const SizedBox(height: KubusSpace.s34),
            for (final file in files) _fileRow(l10n, file),
          ],
          if (!_busy && intake.workspaceId != null && !_locked) ...[
            HomeLink(
              l10n.spatialSourceDelete,
              _delete,
              destructive: true,
              start: true,
            ),
          ],
          if (_busy && _transferring) ...[
            const SizedBox(height: KubusSpace.s13),
            Text(l10n.spatialDraftUploadSending, style: type.small),
          ],
          for (final error in errors) ...[
            const SizedBox(height: KubusSpace.s13),
            Semantics(
              liveRegion: true,
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Container(
                    width: 13,
                    height: 13,
                    color: KubusColorRoles.of(context).destructive,
                  ),
                  const SizedBox(width: KubusSpace.s13),
                  Expanded(child: Text(error, style: type.body)),
                ],
              ),
            ),
          ],
          if (mainAction != null) ...[
            const SizedBox(height: KubusSpace.s21),
            mainAction,
          ],
          // A ready result does not end the work: a new attempt can still be
          // started, under the permission ticked above.
          if (candidateReady && canStart && !_transferring) ...[
            const SizedBox(height: KubusSpace.s13),
            KubusButton(
              form: true,
              variant: KubusButtonVariant.secondary,
              label: l10n.spatialReconstructionStart,
              onPressed: ready && _processingPermissionAccepted && !_busy
                  ? _startReconstruction
                  : null,
            ),
          ],
          if (secondary.isNotEmpty) ...[
            const SizedBox(height: KubusSpace.s13),
            Wrap(
              spacing: KubusSpace.s21,
              runSpacing: KubusSpace.s8,
              children: secondary,
            ),
          ],
          if (!wide) ...[
            const SizedBox(height: KubusSpace.s55),
            Text(l10n.spatialSourceFormats, style: type.small),
            const SizedBox(height: KubusSpace.s13),
            KubusFamilyBrandText(l10n.spatialSourceRetention,
                style: type.small),
          ],
        ],
      );
    }

    return KubusPage(
      title: l10n.spatialPhotosWord,
      place: KubusPlace.ar,
      splitFrom: 761,
      beside: artwork == null || artwork.title.trim().isEmpty
          ? null
          : KubusFamilyBrandText(artwork.title.trim(), style: type.subheading),
      side: wide && _readable && !(_refreshFailed && intake == null)
          ? side
          : const <Widget>[],
      slivers: [
        SliverToBoxAdapter(
          child: Align(
            alignment: AlignmentDirectional.topStart,
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 620),
              child: SizedBox(width: double.infinity, child: content),
            ),
          ),
        ),
      ],
    );
  }
}
