import 'dart:math' as math;
import 'dart:typed_data';

import 'package:art_kubus/widgets/common/kubus_family_brand.dart';
import 'package:crypto/crypto.dart' as crypto;
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../l10n/app_localizations.dart';
import '../../models/spatial_upload_draft.dart';
import '../../providers/artwork_provider.dart';
import '../../providers/profile_provider.dart';
import '../../services/backend_api_service.dart';
import '../../services/spatial_upload_source.dart';
import '../../utils/kubus_family_tokens.dart';
import '../../utils/spatial_review_action.dart';
import '../../widgets/home/home_parts.dart';
import '../../widgets/inline_loading.dart';
import '../../widgets/kubus_button.dart';
import '../../widgets/navigation/kubus_page.dart';
import '../../widgets/navigation/kubus_place.dart';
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
  readFailed,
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

  bool get _busy => _phase != _UploadPhase.idle;

  /// Whether the session is still the screen's own. When it is not, the step
  /// that asked stops, and the draft is read again once the session is the
  /// screen's own, so the screen never keeps progress it has not read back.
  bool _stillOwn() {
    if (_readable) return true;
    _readDue = true;
    return false;
  }

  SpatialUploadDraft? _draft;
  Map<String, dynamic>? _submission;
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
      _draft = null;
      _submission = null;
      _loaded = false;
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
      Map<String, dynamic>? submission;
      if (draft?.ready == true) {
        final details = await _api.getSpatialDraftReview(draft!);
        if (serial != _loadSerial) return;
        if (!_readable) {
          _readDue = true;
          return;
        }
        final rawSubmission = details['submission'];
        if (rawSubmission is Map) {
          submission = rawSubmission.cast<String, dynamic>();
        }
      }
      setState(() {
        _draft = draft;
        _submission = submission;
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
          : _UploadProblem.readFailed);
    } catch (_) {
      if (serial != _loadSerial) return;
      if (!_readable) {
        _readDue = true;
        return;
      }
      _setProblem(_UploadProblem.readFailed);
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
      builder: (context) => KubusAlertDialog(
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
    final type = KubusFamilyType.of(context);
    context.watch<ProfileProvider?>();
    final artwork = context.watch<ArtworkProvider?>()?.getArtworkById(
          widget.artworkId,
        );
    final title = artwork?.title.trim();
    final wide = MediaQuery.sizeOf(context).width >= 761;
    final draft = _draft;
    final busy = _phase != _UploadPhase.idle;
    final progress =
        draft == null ? null : draft.receivedBytes / draft.sizeBytes;
    final submissionState = _submission == null
        ? null
        : _submission!['state'] == 'withdrawn'
            ? 'withdrawn'
            : (_submission!['deliveryState'] ?? _submission!['state']);
    final status = switch (_phase) {
      _UploadPhase.loading => l10n.spatialDraftUploadLoading,
      _UploadPhase.checking => l10n.spatialDraftUploadChecking,
      _UploadPhase.sending => l10n.spatialDraftUploadSending,
      _ => draft == null
          ? null
          : _submission == null
              ? draft.ready
                  ? l10n.spatialDraftUploadReady
                  : l10n.spatialDraftUploadIncomplete
              : switch (submissionState) {
                  'publishing' => l10n.spatialReviewPublishing,
                  'failed' => l10n.spatialReviewDeliveryFailed,
                  'published' => l10n.spatialReviewPublished,
                  'pending_verification' => l10n.spatialReviewPending,
                  'information_required' => l10n.spatialReviewChanges,
                  'withdrawn' => l10n.spatialReviewWithdrawn,
                  _ => l10n.spatialReviewHeld,
                },
    };
    final problem = switch (_problem) {
      _UploadProblem.unavailable => l10n.spatialDraftUploadUnavailable,
      _UploadProblem.readFailed => l10n.commonDidNotLoad,
      _UploadProblem.failed => l10n.spatialDraftUploadFailed,
      _UploadProblem.unsupported => l10n.spatialDraftUploadUnsupported,
      _UploadProblem.tooLarge => l10n.spatialDraftUploadTooLarge,
      _UploadProblem.differentFile => l10n.spatialDraftUploadDifferentFile,
      null => null,
    };

    final smallPrint = <Widget>[
      Text(l10n.spatialDraftUploadFormats, style: type.small),
      const SizedBox(height: KubusSpace.s13),
      KubusFamilyBrandText(l10n.spatialPilotNodeExplanation, style: type.small),
    ];
    final textActions = <Widget>[
      if (_phase == _UploadPhase.checking || _phase == _UploadPhase.sending)
        HomeLink(
          l10n.spatialDraftUploadPause,
          () => setState(() => _pauseRequested = true),
          start: true,
        ),
      if (!_busy && _sourceIntakeAvailable)
        HomeLink(
          l10n.spatialSourceTitle,
          () => Navigator.of(context).push(MaterialPageRoute<void>(
            builder: (_) => ArtworkSpatialSourceScreen(
              artworkId: widget.artworkId,
              accountKey: _accountKey,
              posterUrl: widget.posterUrl,
            ),
          )),
          start: true,
        ),
      TextButton(
        style: TextButton.styleFrom(
          alignment: AlignmentDirectional.centerStart,
          minimumSize: const Size(44, 44),
          padding: EdgeInsets.zero,
        ),
        onPressed: () => Navigator.of(context).push(MaterialPageRoute<void>(
          builder: (_) => const AvailabilityNodeOperatorScreen(),
        )),
        child: KubusFamilyBrandText(
          l10n.availabilityNodeTitle,
          style: type.link.copyWith(
            decoration: TextDecoration.underline,
            decorationColor: KubusFamilyColors.of(context).active,
          ),
        ),
      ),
      if (!_busy && draft != null && _submission == null)
        HomeLink(
          l10n.spatialDraftUploadRemoveTitle,
          _remove,
          destructive: true,
          start: true,
        ),
    ];

    Widget content;
    if (!_readable) {
      content = Text(l10n.spatialAccountSignInRequired, style: type.body);
    } else if (_phase == _UploadPhase.loading) {
      content = Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(l10n.spatialDraftUploadLoading, style: type.body),
          const SizedBox(height: KubusSpace.s21),
          const InlineLoading(width: 24, height: 24, tileSize: 6),
        ],
      );
    } else if (_problem == _UploadProblem.readFailed) {
      content = HomeMessage(l10n.commonDidNotLoad, retry: _load);
    } else if (_problem == _UploadProblem.unavailable) {
      content = Text(l10n.spatialDraftUploadUnavailable, style: type.body);
    } else {
      final currentStatus = status ?? l10n.spatialDraftUploadIntro;
      final mainAction = draft?.ready == true
          ? KubusButton(
              form: true,
              label: spatialReviewCanSubmitAgain(_submission)
                  ? l10n.spatialReviewTitle
                  : l10n.spatialReviewOpen,
              onPressed: busy
                  ? null
                  : () async {
                      await Navigator.of(context).push(
                        MaterialPageRoute<void>(
                          builder: (_) => ArtworkSpatialReviewScreen(
                            draft: draft!,
                            accountKey: _accountKey,
                            posterUrl: widget.posterUrl,
                          ),
                        ),
                      );
                      await _load();
                    },
            )
          : _loaded
              ? KubusButton(
                  form: true,
                  label: draft == null
                      ? l10n.spatialDraftUploadChoose
                      : l10n.spatialDraftUploadResume,
                  onPressed: busy ? null : _upload,
                )
              : null;
      content = Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Semantics(
            liveRegion: true,
            child: Text(currentStatus, style: type.body),
          ),
          if (draft != null) ...[
            const SizedBox(height: KubusSpace.s21),
            Text(
              draft.fileName,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: type.subheading,
            ),
            const SizedBox(height: KubusSpace.s8),
            Row(
              children: [
                Expanded(
                  child: InlineLoading(
                    height: 4,
                    progress: progress,
                    animate: false,
                  ),
                ),
                const SizedBox(width: KubusSpace.s13),
                // The bar already says the figure to a screen reader.
                ExcludeSemantics(
                  child:
                      Text('${(progress! * 100).round()}%', style: type.small),
                ),
              ],
            ),
          ],
          if (problem != null) ...[
            const SizedBox(height: KubusSpace.s13),
            Semantics(liveRegion: true, child: Text(problem, style: type.body)),
          ],
          if (mainAction != null) ...[
            const SizedBox(height: KubusSpace.s21),
            mainAction,
          ],
          if (textActions.isNotEmpty) ...[
            const SizedBox(height: KubusSpace.s13),
            Wrap(
              spacing: KubusSpace.s21,
              runSpacing: KubusSpace.s8,
              children: textActions,
            ),
          ],
          if (!wide) ...[
            const SizedBox(height: KubusSpace.s55),
            ...smallPrint,
          ],
        ],
      );
    }

    final showSmallPrint = wide &&
        _readable &&
        _problem != _UploadProblem.readFailed &&
        _problem != _UploadProblem.unavailable;
    return KubusPage(
      title: l10n.spatialUploadWord,
      place: KubusPlace.ar,
      splitFrom: 761,
      beside: title == null || title.isEmpty
          ? null
          : Text(title, style: type.subheading),
      side: showSmallPrint ? smallPrint : const <Widget>[],
      slivers: [
        SliverToBoxAdapter(
          child: Align(
            alignment: AlignmentDirectional.topStart,
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 620),
              child: content,
            ),
          ),
        ),
      ],
    );
  }
}
