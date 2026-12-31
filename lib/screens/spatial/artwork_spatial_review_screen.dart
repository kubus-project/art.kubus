import 'dart:async';
import 'dart:convert';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:crypto/crypto.dart' as crypto;
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../widgets/common/kubus_date_picker.dart';
import '../../l10n/app_localizations.dart';
import '../../models/kubus_node_models.dart';
import '../../models/spatial_upload_draft.dart';
import '../../providers/kubus_node_provider.dart';
import '../../providers/profile_provider.dart';
import '../../services/backend_api_service.dart';
import '../../services/kubus_node_service.dart';
import '../../services/spatial_device_class.dart';
import '../../services/spatial_web_delivery.dart';
import '../../utils/kubus_family_tokens.dart';
import '../../utils/node_state_presentation.dart';
import '../../utils/spatial_review_action.dart';
import '../../widgets/home/home_parts.dart';
import '../../widgets/inline_loading.dart';
import '../../widgets/common/kubus_check_square.dart';
import '../../widgets/common/kubus_family_brand.dart';
import '../../widgets/creator/flat/creator_fields.dart';
import '../../widgets/kubus_button.dart';
import '../../widgets/navigation/kubus_page.dart';
import '../../utils/kubus_date_format.dart';
import '../../widgets/navigation/kubus_place.dart';
import '../../widgets/spatial/spatial_account_rebuild.dart';
import '../../widgets/spatial/spatial_viewer.dart';
import '../../widgets/creator/flat/unsaved_guard.dart';

class ArtworkSpatialReviewScreen extends StatefulWidget {
  const ArtworkSpatialReviewScreen({
    required this.draft,
    required this.accountKey,
    this.posterUrl,
    this.reconstructionId,
    this.onSubmissionRead,
    @visibleForTesting this.viewerBuilder,
    super.key,
  });

  final SpatialUploadDraft draft;

  /// Identifies the reconstruction's candidate endpoint. Prepared uploads use
  /// the artwork's draft endpoint instead.
  final String? reconstructionId;

  /// The account the opening screen belongs to, passed by that screen. The
  /// review is bound to it, not to whoever holds the session when this route is
  /// built: a switch that began as the route was pushed would otherwise bind
  /// the review to the other account, and show that account the candidate's
  /// file name. The mask review takes its account the same way.
  final String accountKey;

  /// The artwork's poster, shown while the preview loads and when it cannot.
  final String? posterUrl;

  /// Lets the mounted Photos route use the submission this review already read.
  final ValueChanged<Map<String, dynamic>?>? onSubmissionRead;

  /// Replaces the spatial viewer (widget tests only).
  final Widget Function(
    SpatialContent content,
    KubusNodeService nodeService,
    Future<Uint8List> Function() privateBytes,
    String? posterUrl,
    ValueChanged<bool> onPrivatePreviewResult,
  )? viewerBuilder;

  @override
  State<ArtworkSpatialReviewScreen> createState() =>
      _ArtworkSpatialReviewScreenState();
}

class _ArtworkSpatialReviewScreenState extends State<ArtworkSpatialReviewScreen>
    with SpatialAccountRebuild<ArtworkSpatialReviewScreen> {
  final _api = BackendApiService();
  final _attribution = TextEditingController();
  final _summary = TextEditingController();
  final _document = TextEditingController();
  final _placement = TextEditingController();
  final _form = GlobalKey<FormState>();
  // Bound to the account the opening screen belongs to, not the session epoch:
  // a same-account token refresh commits a new epoch and must not end the review.
  late final String _accountKey = widget.accountKey;
  Map<String, dynamic>? _details;
  String? _markerId;
  DateTime? _captureDate;
  bool _confirmed = false;
  String? _processingConsentDigest;
  bool _showPreview = false;
  bool _busy = false;
  bool _failed = false;
  bool _readFailed = false;
  bool _previewFailed = false;
  bool _formEdited = false;
  bool _placementOpen = false;

  /// The backend refused the submission because it does not name both variants
  /// as reviewed. The failure then says to open both again, and the variants
  /// opened so far stop counting (see [_submit]).
  bool _variantsRefused = false;

  /// The variant the artist picked in the preview control. Null until the
  /// artist picks one: a constrained device then starts on the lightweight
  /// companion, and every other device starts on the full file.
  bool? _lightweightChoice;

  /// Bumped whenever the view changes: a switch of variant, a retry after a
  /// failure, and the preview being opened or closed. Each change gives the
  /// viewer a fresh key, so it asks for the bytes again, and a request made for
  /// an earlier view can tell that its view is no longer on screen.
  int _previewAttempt = 0;

  /// The variants whose digest-checked bytes the viewer confirmed it loaded.
  /// When the candidate has a lightweight companion, both must be in here
  /// before submit (contract 4.2).
  final Set<String> _openedVariants = <String>{};

  /// The variant names the backend accepts in `variantsReviewed`.
  static const _variantFull = 'full';
  static const _variantLightweight = 'lightweight';

  /// The refusal the backend sends, with HTTP 422, for a submission that does
  /// not name both variants as reviewed.
  static const _variantsNotReviewedCode = 'SPATIAL_DRAFT_VARIANTS_NOT_REVIEWED';

  /// The refusal the backend sends, with HTTP 409, when the candidate it holds
  /// is not the one the artist named: it changed after the artist opened it.
  static const _candidateChangedCode = 'SPATIAL_DRAFT_CANDIDATE_CHANGED';

  /// The candidate's digest as the artist's read gave it: the digest of both
  /// variants when there is a lightweight companion. Null until a read gives a
  /// usable one. It names the candidate the artist reviews.
  String? _candidateDigest;

  /// The candidate digest the opened variants were checked against: the one
  /// the read gave when the first of them was shown. Only a submission that
  /// names it is sent, so a candidate changed since then is refused by the
  /// backend, not reviewed as its new bytes.
  String? _openedDigest;

  /// Set when the backend refused the submission because the candidate changed
  /// after both variants were opened. The line says so; a read clears it.
  bool _candidateChanged = false;

  late final bool _constrained = SpatialDeviceClass.constrained;

  /// Whether requests may be sent and their answers shown. While another
  /// account's switch is being stored, the live token still belongs to the other
  /// account, and a request sent then would carry that token. That holds for the
  /// submit and the retirement as much as for the reads: a submission made then
  /// would be stored under the other account's token. See the mask review.
  bool get _readable =>
      mounted &&
      _api.isSessionOfAccount(_accountKey) &&
      _api.authAccountKey == _accountKey;

  /// Whether the review must be read again once its own session is back: it
  /// was built, or a read ended, while another account held the session.
  bool _readDue = false;

  /// Counts the reads started. Only the latest read may change the screen.
  int _readSerial = 0;
  late SpatialUploadDraft _draft = widget.draft;
  bool _reloadDraft = false;

  /// The companion of the candidate, when it is complete. A candidate
  /// without one is reviewed in its full file alone.
  SpatialUploadDraft? get _lightweight {
    final light = _draft.lightweight;
    return light != null && light.ready ? light : null;
  }

  bool get _previewIsLightweight =>
      _lightweight != null && (_lightweightChoice ?? _constrained);
  SpatialUploadDraft get _previewDraft =>
      _previewIsLightweight ? _lightweight! : _draft;

  /// Every candidate must be opened in its full preview. A candidate with a
  /// lightweight companion also needs that variant opened for the same digest.
  bool get _variantsOpened =>
      _openedDigest != null &&
      _openedDigest == _candidateDigest &&
      _openedVariants.contains(_variantFull) &&
      (_lightweight == null || _openedVariants.contains(_variantLightweight));

  /// The candidate digest a submission names. A candidate with a lightweight
  /// companion is named by the digest both variants were opened for. One
  /// without is named by the digest the read gave: the backend checks the digest
  /// on every submission, with or without a companion (contract 36), so a
  /// submission that names none is refused. Null when there is none, and then
  /// the submit stays closed.
  String? get _submittedDigest =>
      _lightweight == null ? _candidateDigest : _openedDigest;

  static const _scopeKeys = <String>{
    'capture',
    'reproduction',
    'third_party_processing',
    'create_3d',
    'public_display',
    'public_distribution',
    'decentralized_replication',
    'download_export',
    'commercial_reuse',
  };
  static const _publicScopeKeys = <String>{
    'capture',
    'reproduction',
    'create_3d',
    'public_display',
    'public_distribution',
    'decentralized_replication',
    'download_export',
  };
  static const _grantPermissions = <String>{
    'capture',
    'private',
    'display',
    'downloads',
    'ipfs',
    'splat',
  };
  static const _claimLayers = <String>[
    'underlying_work',
    'source_media',
    'spatial_representation',
  ];

  bool get _knownOrigin =>
      _draft.origin == 'reconstruction' || _draft.origin == 'upload';
  bool get _requiresProcessingConsent => _draft.origin == 'reconstruction';
  bool get _processingConsentConfirmed =>
      !_requiresProcessingConsent ||
      (_processingConsentDigest != null &&
          _processingConsentDigest == _candidateDigest);

  bool _isGrantReady(Map<String, dynamic>? details) {
    if (details == null) return false;
    final missing = details['missingGrantPermissions'];
    if (missing is! List ||
        missing.any((permission) =>
            permission is! String || !_grantPermissions.contains(permission)) ||
        missing.isNotEmpty) {
      return false;
    }
    final grant = details['grant'];
    if (grant is! Map || grant['status'] != 'active') return false;
    final validFromValue = grant['validFrom'];
    final validUntilValue = grant['validUntil'];
    if (validFromValue is! String ||
        (validUntilValue != null && validUntilValue is! String)) {
      return false;
    }
    final validFrom = DateTime.tryParse(validFromValue);
    final validUntil = validUntilValue == null
        ? null
        : DateTime.tryParse(validUntilValue as String);
    final now = DateTime.now().toUtc();
    if (validFrom == null ||
        (validUntilValue != null && validUntil == null) ||
        (validUntil != null && !validUntil.isAfter(validFrom)) ||
        now.isBefore(validFrom.toUtc()) ||
        (validUntil != null && !now.isBefore(validUntil.toUtc()))) {
      return false;
    }
    final scopes = details['requiredScopes'];
    final scopeKeys =
        scopes is Map ? scopes.keys.whereType<String>().toSet() : <String>{};
    if (scopes is! Map ||
        scopeKeys.length != scopes.length ||
        scopeKeys.length != _scopeKeys.length ||
        !_scopeKeys.every(scopeKeys.contains) ||
        scopes.values.any((value) => value is! bool) ||
        _publicScopeKeys.any((key) => scopes[key] != true)) {
      return false;
    }
    if (scopes['third_party_processing'] != _requiresProcessingConsent ||
        scopes['commercial_reuse'] != false) {
      return false;
    }
    return true;
  }

  bool _captureWithinGrant(
    Map<String, dynamic>? details,
    DateTime? capture,
  ) {
    if (capture == null || !_isGrantReady(details)) return false;
    final grant = details!['grant'] as Map;
    final validFrom = DateTime.parse(grant['validFrom'] as String).toUtc();
    final validUntilValue = grant['validUntil'];
    final validUntil = validUntilValue == null
        ? null
        : DateTime.parse(validUntilValue as String).toUtc();
    final capturedAt = capture.toUtc();
    return !capturedAt.isBefore(validFrom) &&
        (validUntil == null || capturedAt.isBefore(validUntil));
  }

  /// Counts a variant as opened, for the candidate [digest] names. Variants
  /// opened for another candidate do not count with these: the artist reviewed a
  /// different candidate for them. Without a digest nothing counts, so the
  /// submit stays closed.
  void _countOpened(String name, String? digest) {
    if (digest == null) return;
    if (_openedDigest != digest) {
      _openedVariants.clear();
      _openedDigest = digest;
    }
    _openedVariants.add(name);
  }

  /// The candidate digest a read gives, when it is a usable one.
  static String? _digestOf(Object? value) =>
      value is String && _candidateDigestPattern.hasMatch(value) ? value : null;

  /// Mirrors the review endpoint's digest over the ready draft variants.
  static String _digestOfDraft(SpatialUploadDraft draft) {
    final companion = draft.lightweight;
    if (companion == null || !companion.ready) return draft.sha256;
    final hashes = {
      _variantFull: draft.sha256,
      _variantLightweight: companion.sha256,
    };
    return crypto.sha256.convert(utf8.encode(jsonEncode(hashes))).toString();
  }

  /// A candidate digest is a SHA-256 in lowercase hex, as the backend writes it.
  static final _candidateDigestPattern = RegExp(r'^[0-9a-f]{64}$');

  @override
  void initState() {
    super.initState();
    _refresh();
  }

  @override
  void dispose() {
    _attribution.dispose();
    _summary.dispose();
    _document.dispose();
    _placement.dispose();
    super.dispose();
  }

  /// Runs after each announced change. The review is read again once its own
  /// session is back, if it was not read for it.
  @override
  void onAccountIdentityChanged() {
    if (_readDue && _readable) _refresh();
  }

  Future<void> _refresh() async {
    if (!_readable) {
      // Nothing is read for another account's session. The review is read when
      // the session is the screen's own again (see onAccountIdentityChanged).
      _readDue = true;
      return;
    }
    final serial = ++_readSerial;
    _readDue = false;
    setState(() {
      _busy = true;
      _failed = false;
      _readFailed = false;
      _variantsRefused = false;
      if (!_reloadDraft) _candidateChanged = false;
    });
    bool canApplyRead() {
      if (serial != _readSerial) return false;
      if (_readable) return true;
      _readDue = true;
      return false;
    }

    try {
      var draft = _draft;
      var details =
          _reloadDraft ? null : await _api.getSpatialDraftReview(draft);
      if (!canApplyRead()) return;
      final digest = _digestOf(details?['candidateDigest']);
      if (digest != null && digest != _digestOfDraft(draft)) {
        setState(_invalidateDraftReview);
      }
      if (_reloadDraft) {
        final artwork = draft.artworkId;
        final reconstruction = widget.reconstructionId;
        final current = reconstruction == null
            ? await _api.getSpatialUploadDraft(artwork)
            : await _api.getSpatialReconstructionCandidate(
                artwork, reconstruction);
        if (!canApplyRead()) return;
        if (current == null || !current.ready || current.artworkId != artwork) {
          throw const FormatException(
              'Current spatial candidate is unavailable');
        }
        draft = current;
        details = await _api.getSpatialDraftReview(draft);
        if (!canApplyRead()) return;
      }
      final review = details!;
      final currentDigest = _digestOf(review['candidateDigest']);
      // Metadata and review details are separate reads. A replacement between
      // them must leave the form closed until a refresh sees the same candidate.
      if (_reloadDraft &&
          currentDigest != null &&
          currentDigest != _digestOfDraft(draft)) {
        throw const FormatException('Spatial candidate changed during refresh');
      }
      final prior = review['submission'] as Map<String, dynamic>?;
      final markers = (review['markers'] as List).cast<Map<String, dynamic>>();
      setState(() {
        _draft = draft;
        _reloadDraft = false;
        _details = review;
        _candidateDigest = currentDigest;
        if (!_formEdited) {
          _markerId = prior?['markerId'] as String? ??
              (markers.length == 1 ? markers.single['id'] as String : null);
          _captureDate =
              DateTime.tryParse(prior?['capturedAt'] as String? ?? '')
                  ?.toLocal();
          _attribution.text = prior?['capturedBy'] as String? ?? '';
        }
      });
      widget.onSubmissionRead?.call(prior);
    } catch (_) {
      if (serial != _readSerial) return;
      if (_readable) {
        setState(() {
          _failed = true;
          _readFailed = true;
        });
      } else {
        _readDue = true;
      }
    } finally {
      // The busy flag is this screen's own: it is cleared whatever the session
      // has become, or a superseded switch would return the screen with its
      // actions disabled. A read that was superseded leaves it to the read that
      // replaced it.
      if (mounted && serial == _readSerial) setState(() => _busy = false);
    }
  }

  void _invalidateDraftReview() {
    _reloadDraft = true;
    _candidateChanged = true;
    _confirmed = false;
    _formEdited = false;
    _processingConsentDigest = null;
    _details = null;
    _candidateDigest = null;
    _openedDigest = null;
    _openedVariants.clear();
    _showPreview = false;
    _previewFailed = false;
    _lightweightChoice = null;
    _previewAttempt++;
  }

  /// Matches acknowledgements to the exact candidate and view that loaded it.
  bool _isCurrentPreview(int attempt, String? digest) =>
      _readable &&
      _showPreview &&
      attempt == _previewAttempt &&
      digest == _candidateDigest;

  Future<Uint8List> _preview({
    required SpatialUploadDraft draft,
    required SpatialUploadDraft shown,
    required bool lightweight,
    required int attempt,
    required String? digest,
  }) async {
    if (!_isCurrentPreview(attempt, digest)) {
      throw StateError('Spatial preview session changed');
    }
    final bytes = await _api.getSpatialDraftPreview(
      draft,
      lightweight: lightweight,
    );
    if (!_isCurrentPreview(attempt, digest) ||
        crypto.sha256.convert(bytes).toString() != shown.sha256) {
      throw StateError('Spatial preview could not be verified');
    }
    return bytes;
  }

  /// Shows one of the two variants. Tapping the variant already on screen
  /// only fetches it again after a failure, or while it is not counted as
  /// opened. A refused submission clears the count of the variant on screen,
  /// so tapping it must fetch and count it again rather than do nothing.
  void _showVariant(bool lightweight) {
    final name = lightweight ? _variantLightweight : _variantFull;
    if (_previewIsLightweight == lightweight &&
        !_previewFailed &&
        _openedVariants.contains(name)) {
      return;
    }
    setState(() {
      _lightweightChoice = lightweight;
      _previewFailed = false;
      _previewAttempt++;
    });
  }

  Map<String, dynamic>? _newPlacement(String value) {
    try {
      final decoded = jsonDecode(value);
      return SpatialWebDelivery.decomposePlacementMatrix(
          decoded is Map ? decoded['matrix'] : decoded);
    } on FormatException {
      return null;
    }
  }

  Future<void> _submit() async {
    final details = _details;
    final capture = _captureDate;
    // The candidate the submission names (see _submittedDigest). Without one the
    // backend refuses the submission, so the submit does not go.
    final candidate = _submittedDigest;
    if (!_readable ||
        _busy ||
        !_confirmed ||
        !_processingConsentConfirmed ||
        !_knownOrigin ||
        !_isGrantReady(details) ||
        !_captureWithinGrant(details, capture) ||
        !_variantsOpened ||
        candidate == null ||
        details == null ||
        _markerId == null ||
        capture == null ||
        !(_form.currentState?.validate() ?? false)) {
      return;
    }
    final grant = Map<String, dynamic>.from(details['grant'] as Map);
    final prior = details['submission'] as Map<String, dynamic>?;
    final transform = _newPlacement(_placement.text) ?? prior?['transform'];
    final scopes = Map<String, dynamic>.from(details['requiredScopes'] as Map);
    // Prepared uploads are already present in private storage. The server may
    // report the reconstruction scope key, but that cannot create permission
    // to send their inputs to a managed provider.
    scopes['third_party_processing'] = _requiresProcessingConsent;
    final owner = details['ownerAccountId'] as String;
    final holders =
        (details['attributions'] as List).cast<Map<String, dynamic>>();
    setState(() {
      _busy = true;
      _failed = false;
      _readFailed = false;
      _variantsRefused = false;
      _candidateChanged = false;
    });
    try {
      await _api.submitSpatialDraft(_draft, {
        'markerId': _markerId,
        'capturedAt': capture.toUtc().toIso8601String(),
        if (_attribution.text.trim().isNotEmpty)
          'capturedBy': _attribution.text.trim(),
        if (transform != null) 'transform': transform,
        if (prior != null) 'expectedSubmissionId': prior['id'],
        if (prior != null) 'expectedRevision': prior['revision'],
        'validFrom': grant['validFrom'],
        'validUntil': grant['validUntil'],
        'scopes': scopes,
        'claims': [
          for (final layer in _claimLayers)
            {
              'layer': layer,
              'basis': 'rights_holder_permission',
              'scopes': scopes,
              'holderRefs': [
                owner,
                if (layer == 'underlying_work')
                  for (final holder in holders) holder['id']
              ],
              'assessment': _summary.text.trim(),
            },
        ],
        'privateEvidence': {
          'summary': _summary.text.trim(),
          'documentReference': _document.text.trim()
        },
        // A candidate with a lightweight companion is reviewed in both
        // variants. The backend refuses the submission unless both are named,
        // so the key is sent only in that case, as it was before this change.
        if (_lightweight != null)
          'variantsReviewed': const [_variantFull, _variantLightweight],
        // The candidate is named with or without a companion, and it is the one
        // the artist reviewed: the digest both variants were opened for, or the
        // digest the read gave. The backend refuses a submission that names
        // another candidate, or none, before it stores anything (contract 36).
        'candidateDigest': candidate,
      });
      if (mounted) setState(() => _formEdited = false);
      // In its own session the screen shows the submission's new state. Once
      // the account has changed the submission is still accepted, so the screen
      // leaves rather than sit on the unavailable state with the submit made.
      if (_readable) {
        // The accepted submission makes the previous form state stale. If the
        // replacement read fails, that old submit must not be offered again.
        setState(() => _details = null);
        await _refresh();
      } else if (mounted && Navigator.canPop(context)) {
        Navigator.of(context).pop();
      }
    } catch (error) {
      if (!mounted) return;
      final refused = error is BackendApiRequestException &&
          error.statusCode == 422 &&
          error.apiCode == _variantsNotReviewedCode;
      // The candidate the backend holds is not the one the artist opened both
      // variants of (it changed since). Those opened marks are for the earlier
      // candidate, so they go, and the candidate is read again.
      final changed = error is BackendApiRequestException &&
          error.statusCode == 409 &&
          error.apiCode == _candidateChangedCode;
      // The backend did not read both variants as reviewed, so the ones opened
      // here must be opened again before a submit can be enabled, whichever
      // session the refusal came in. Without this the same submit would be
      // refused again.
      if (changed) {
        setState(() {
          _invalidateDraftReview();
          _busy = false;
        });
        await _refresh();
        return;
      }
      if (refused) {
        _openedVariants.clear();
        _openedDigest = null;
      }
      setState(() {
        // The refusal is shown only in the artist's own session. The busy flag
        // is this screen's own, so it is cleared whatever the session is now.
        if (_readable) {
          _failed = true;
          _readFailed = false;
          _variantsRefused = refused;
        }
        _busy = false;
      });
    }
  }

  Future<void> _newCandidate(Map<String, dynamic> prior) async {
    if (!_readable || _busy) return;
    setState(() {
      _busy = true;
      _failed = false;
      _readFailed = false;
      _variantsRefused = false;
    });
    try {
      await _api.retireSpatialDraft(
          _draft, prior['id'] as String, prior['revision'] as int);
      // The retirement is accepted, so the screen is done whatever the session
      // is now, as the mask review leaves once its decisions are accepted.
      if (mounted) Navigator.of(context).pop();
    } catch (_) {
      // The busy flag is cleared whatever the session is now (see _refresh).
      if (!mounted) return;
      setState(() {
        if (_readable) {
          _failed = true;
          _readFailed = false;
        }
        _busy = false;
      });
    }
  }

  List<Widget> _previewSection(
    AppLocalizations l10n,
    KubusNodeProvider node,
    Map<String, dynamic>? prior,
  ) {
    final shown = _previewDraft;
    final light = _previewIsLightweight;
    final companion = _lightweight;
    final content = SpatialContent(
      id: shown.id,
      type: 'gaussianSplat',
      artworkId: shown.artworkId,
      captureId: shown.id,
      capturedAt: _captureDate ?? DateTime.now(),
      transform: _newPlacement(_placement.text) ??
          (prior?['transform'] as Map<String, dynamic>?),
      variants: [
        SpatialVariant(
            role: 'spatial_preview',
            cid: shown.sha256,
            sizeBytes: shown.sizeBytes,
            mimeType: 'application/octet-stream',
            format: shown.format,
            storageClass: 'hot')
      ],
      unpublished: true,
    );
    final builder = widget.viewerBuilder;
    final draft = _draft;
    final attempt = _previewAttempt;
    final digest = _candidateDigest;
    final viewerKey =
        '${prior?['id'] ?? draft.id}-${light ? 'light' : 'full'}-$attempt';
    Future<Uint8List> loadBytes() => _preview(
          draft: draft,
          shown: shown,
          lightweight: light,
          attempt: attempt,
          digest: digest,
        );
    void onResult(bool ready) {
      if (!_isCurrentPreview(attempt, digest)) return;
      setState(() {
        _previewFailed = !ready;
        if (ready) {
          _countOpened(light ? _variantLightweight : _variantFull, digest);
        }
      });
    }

    return [
      if (light)
        Padding(
          padding: const EdgeInsets.only(bottom: KubusSpace.s13),
          child: Semantics(
              liveRegion: true,
              child: Text(l10n.spatialReviewLightweightNotice)),
        ),
      ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 560),
        child: AspectRatio(
          aspectRatio: 4 / 5,
          child: builder != null
              ? KeyedSubtree(
                  key: ValueKey(viewerKey),
                  child: builder(content, node.service, loadBytes,
                      widget.posterUrl, onResult))
              : SpatialViewer(
                  key: ValueKey(viewerKey),
                  nodeService: node.service,
                  privateBytes: loadBytes,
                  onPrivatePreviewResult: onResult,
                  posterUrl: widget.posterUrl,
                  content: content,
                ),
        ),
      ),
      if (_previewFailed)
        Padding(
          padding: const EdgeInsets.only(top: KubusSpace.s13),
          child: Semantics(
            liveRegion: true,
            child: HomeMessage(
              l10n.commonDidNotLoad,
              retry: () => _showVariant(light),
            ),
          ),
        ),
      if (companion != null) _variantControl(l10n, companion, light),
    ];
  }

  /// The two-option control of a candidate with a lightweight companion. Both
  /// sizes are always visible, and the line under the choice says what the
  /// lightweight variant is, so the artist knows what they are checking.
  Widget _variantControl(
    AppLocalizations l10n,
    SpatialUploadDraft companion,
    bool lightweightShown,
  ) {
    final choice = CreatorChoice<String>(
      key: const ValueKey('spatial-review-variant-lightweight'),
      label: l10n.spatialReviewPreview,
      options: [
        (
          _variantFull,
          l10n.spatialReviewVariantFull(
              NodeStatePresentation.formatBytes(_draft.sizeBytes)),
        ),
        (
          _variantLightweight,
          l10n.spatialReviewVariantLightweight(
              NodeStatePresentation.formatBytes(companion.sizeBytes)),
        ),
      ],
      selected: lightweightShown ? _variantLightweight : _variantFull,
      onSelected: (variant) => _showVariant(
        variant == _variantLightweight,
      ),
      onSelectedAgain: () => _showVariant(lightweightShown),
      help: _constrained
          ? l10n.spatialLoadFullQualitySemantics
          : l10n.spatialReviewVariantExplainer,
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const SizedBox(height: KubusSpace.s13),
        if (_constrained)
          Tooltip(message: l10n.spatialLoadFullQualitySemantics, child: choice)
        else
          choice,
      ],
    );
  }

  Widget _checkRow({
    required Key key,
    required bool value,
    required bool enabled,
    required String label,
    Widget? detail,
    required ValueChanged<bool> onChanged,
  }) {
    final type = KubusFamilyType.of(context);
    final lineHeight =
        MediaQuery.textScalerOf(context).scale(type.body.fontSize ?? 17) *
            (type.body.height ?? 1);
    return Semantics(
      checked: value,
      enabled: enabled,
      label: label,
      onTap: enabled ? () => onChanged(!value) : null,
      child: ExcludeSemantics(
        child: InkWell(
          key: key,
          onTap: enabled ? () => onChanged(!value) : null,
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 44),
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: KubusSpace.s8),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Padding(
                    padding: EdgeInsets.only(
                        // Smaller system text makes the line lower than the square.
                        top: math.max(0, (lineHeight - 24) / 2)),
                    child: KubusCheckSquare(value: value, enabled: enabled),
                  ),
                  const SizedBox(width: KubusSpace.s13),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [Text(label), if (detail != null) detail],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    context.watch<ProfileProvider?>();
    final l10n = AppLocalizations.of(context)!;
    final type = KubusFamilyType.of(context);
    final details = _details;
    final prior = details?['submission'] as Map<String, dynamic>?;
    final markers =
        (details?['markers'] as List? ?? const []).cast<Map<String, dynamic>>();
    final state = prior?['state'];
    final statusState =
        state == 'withdrawn' ? 'withdrawn' : (prior?['deliveryState'] ?? state);
    final status = switch (statusState) {
      'publishing' => l10n.spatialReviewPublishing,
      'failed' => l10n.spatialReviewDeliveryFailed,
      'published' => l10n.spatialReviewPublished,
      'pending_verification' => l10n.spatialReviewPending,
      'information_required' => l10n.spatialReviewChanges,
      'withdrawn' => l10n.spatialReviewWithdrawn,
      null => null,
      _ => l10n.spatialReviewHeld,
    };
    final editable = details != null && spatialReviewCanSubmitAgain(prior);
    final node = context.read<KubusNodeProvider?>();
    final companion = _lightweight;
    String? missingReason;
    if (editable && _isGrantReady(details)) {
      if (markers.isEmpty) {
        missingReason = l10n.spatialReviewNoMarker;
      } else if (_markerId == null) {
        missingReason = l10n.spatialReviewNeedMarker;
      } else if (_captureDate == null) {
        missingReason = l10n.spatialReviewNeedDate;
      } else if (!_captureWithinGrant(details, _captureDate)) {
        missingReason = l10n.spatialReviewDateOutside;
      } else if (!_confirmed) {
        missingReason = l10n.spatialReviewNeedConfirm;
      } else if (_lightweight == null && !_variantsOpened) {
        missingReason = l10n.spatialReviewNeedPreview;
      }
    }
    final Widget content = !_readable
        ? Text(l10n.spatialAccountSignInRequired)
        : _readFailed && details == null
            ? Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  if (_candidateChanged)
                    Semantics(
                      liveRegion: true,
                      child: Text(l10n.spatialReviewCandidateChanged),
                    ),
                  HomeMessage(l10n.commonDidNotLoad, retry: _refresh),
                ],
              )
            : Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  if (details?['artworkTitle'] case final String title)
                    Text(title, style: type.subheading),
                  if (!_reloadDraft) Text(_draft.fileName),
                  if (status != null)
                    Semantics(liveRegion: true, child: Text(status)),
                  if (prior?['decisionNote'] case final String note
                      when note.isNotEmpty)
                    Text(note),
                  if (_busy) const InlineLoading(height: 4),
                  if (_failed)
                    Text(_readFailed
                        ? l10n.commonDidNotLoad
                        : _variantsRefused
                            ? l10n.spatialReviewVariantsNotReviewed
                            : l10n.spatialReviewFailed),
                  if (_candidateChanged)
                    Semantics(
                      liveRegion: true,
                      child: Text(l10n.spatialReviewCandidateChanged),
                    ),
                  const SizedBox(height: KubusSpace.s21),
                  Wrap(
                    spacing: KubusSpace.s21,
                    runSpacing: KubusSpace.s8,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      if (node != null)
                        KubusButton(
                          form: true,
                          // One ink action: once the form stands below, that
                          // is its submit.
                          variant: editable && _isGrantReady(details)
                              ? KubusButtonVariant.secondary
                              : KubusButtonVariant.primary,
                          label: _showPreview
                              ? l10n.spatialReviewClosePreview
                              : l10n.spatialReviewPreview,
                          onPressed: _busy || details == null
                              ? null
                              : () => setState(() {
                                    _showPreview = !_showPreview;
                                    _previewFailed = false;
                                    // A request for the view that was closed must
                                    // not count once the preview is open again.
                                    _previewAttempt++;
                                  }),
                        ),
                      if (!_busy)
                        HomeLink(
                          _readFailed
                              ? l10n.commonRetry
                              : l10n.spatialReviewRefresh,
                          () => unawaited(_refresh()),
                          start: true,
                        ),
                    ],
                  ),
                  if (prior != null &&
                      (state == 'information_required' ||
                          state == 'withdrawn' ||
                          prior['deliveryState'] == 'published' ||
                          prior['deliveryState'] == 'held'))
                    HomeLink(
                      l10n.spatialReviewNewCandidate,
                      () => unawaited(_newCandidate(prior)),
                      start: true,
                    ),
                  if (_showPreview && node != null && details != null) ...[
                    const SizedBox(height: KubusSpace.s21),
                    ..._previewSection(l10n, node, prior),
                  ],
                  if (editable && !_isGrantReady(details)) ...[
                    const SizedBox(height: KubusSpace.s21),
                    Text(l10n.spatialReviewGrantRequired),
                  ],
                  if (editable && _isGrantReady(details))
                    Padding(
                      padding: const EdgeInsets.only(top: KubusSpace.s21),
                      child: Form(
                        key: _form,
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const SizedBox(height: KubusSpace.s13),
                            if (markers.isNotEmpty)
                              CreatorChoice<String?>(
                                label: l10n.spatialReviewMarker,
                                options: [
                                  for (final marker in markers)
                                    (
                                      marker['id'] as String,
                                      (marker['name'] as String?) ??
                                          marker['id'] as String,
                                    ),
                                ],
                                selected: markers.any(
                                        (marker) => marker['id'] == _markerId)
                                    ? _markerId
                                    : null,
                                onSelected: _busy
                                    ? null
                                    : (value) => setState(() {
                                          _markerId = value;
                                          _formEdited = true;
                                        }),
                              ),
                            const SizedBox(height: KubusSpace.s13),
                            if (_captureDate != null) ...[
                              CreatorLabel(l10n.spatialReviewDate),
                              const SizedBox(height: KubusSpace.s8),
                            ],
                            KubusButton(
                              key: const ValueKey('spatial-review-date'),
                              form: true,
                              variant: KubusButtonVariant.secondary,
                              label: _captureDate == null
                                  ? l10n.spatialReviewDate
                                  : '${MaterialLocalizations.of(context).formatMediumDate(_captureDate!)} · ${KubusDateFormat.wallClock(context, _captureDate!)}',
                              onPressed: _busy
                                  ? null
                                  : () async {
                                      final now = DateTime.now();
                                      final date = await showKubusDatePicker(
                                          context: context,
                                          title: l10n.spatialReviewDate,
                                          initialDate: _captureDate ?? now,
                                          firstDate: DateTime(1900),
                                          lastDate: now);
                                      if (!context.mounted ||
                                          !_readable ||
                                          date == null) {
                                        return;
                                      }
                                      final time = await showKubusTimePicker(
                                        context: context,
                                        title: l10n.spatialReviewDate,
                                        initialTime: TimeOfDay.fromDateTime(
                                            _captureDate ?? now),
                                      );
                                      if (!mounted ||
                                          !_readable ||
                                          time == null) {
                                        return;
                                      }
                                      setState(() {
                                        _captureDate = DateTime(
                                          date.year,
                                          date.month,
                                          date.day,
                                          time.hour,
                                          time.minute,
                                        );
                                        _formEdited = true;
                                      });
                                    },
                            ),
                            const SizedBox(height: KubusSpace.s13),
                            // These fields are read-only while a submission is sent.
                            CreatorTextBox(
                              controller: _attribution,
                              readOnly: _busy,
                              onChanged: (_) =>
                                  setState(() => _formEdited = true),
                              maxLength: 160,
                              label: l10n.spatialReviewAttribution,
                            ),
                            const SizedBox(height: KubusSpace.s13),
                            HomeLink(
                              l10n.spatialReviewPlacement,
                              () => setState(
                                  () => _placementOpen = !_placementOpen),
                              start: true,
                            ),
                            const SizedBox(height: KubusSpace.s13),
                            if (_placementOpen)
                              CreatorTextBox(
                                controller: _placement,
                                readOnly: _busy,
                                maxLines: 3,
                                onChanged: (_) =>
                                    setState(() => _formEdited = true),
                                helper: l10n.spatialReviewPlacementHelp,
                                validator: (value) => value == null ||
                                        value.trim().isEmpty ||
                                        _newPlacement(value) != null
                                    ? null
                                    : l10n.spatialReviewPlacementInvalid,
                                label: l10n.spatialReviewPlacement,
                              ),
                            const SizedBox(height: KubusSpace.s13),
                            CreatorTextBox(
                              controller: _summary,
                              readOnly: _busy,
                              maxLength: 2000,
                              maxLines: 3,
                              onChanged: (_) =>
                                  setState(() => _formEdited = true),
                              validator: (value) =>
                                  value == null || value.trim().isEmpty
                                      ? l10n.spatialReviewRequiredField
                                      : null,
                              label: l10n.spatialReviewEvidence,
                            ),
                            const SizedBox(height: KubusSpace.s13),
                            CreatorTextBox(
                              controller: _document,
                              readOnly: _busy,
                              maxLength: 128,
                              onChanged: (_) =>
                                  setState(() => _formEdited = true),
                              validator: (value) =>
                                  value == null || value.trim().isEmpty
                                      ? l10n.spatialReviewRequiredField
                                      : null,
                              label: l10n.spatialReviewDocument,
                            ),
                            const SizedBox(height: KubusSpace.s13),
                            _checkRow(
                              key:
                                  const ValueKey('spatial-review-rights-check'),
                              value: _confirmed,
                              enabled: !_busy,
                              label: l10n.spatialReviewConfirm,
                              detail: companion == null
                                  ? null
                                  : Text(l10n.spatialReviewVariantsConfirmed(
                                      NodeStatePresentation.formatBytes(
                                          _draft.sizeBytes),
                                      NodeStatePresentation.formatBytes(
                                          companion.sizeBytes))),
                              onChanged: (value) => setState(() {
                                _confirmed = value;
                                _formEdited = true;
                              }),
                            ),
                            if (_requiresProcessingConsent) ...[
                              const SizedBox(height: KubusSpace.s13),
                              _checkRow(
                                key: const ValueKey(
                                    'spatial-review-processing-check'),
                                value: _processingConsentConfirmed,
                                enabled: !_busy && _candidateDigest != null,
                                label: l10n.spatialReviewProcessingConsentTitle,
                                detail: KubusFamilyBrandText(
                                    l10n.spatialReviewProcessingConsent),
                                onChanged: (value) => setState(() {
                                  _processingConsentDigest =
                                      value ? _candidateDigest : null;
                                  _formEdited = true;
                                }),
                              ),
                            ],
                            const SizedBox(height: KubusSpace.s13),
                            KubusFamilyBrandText(
                                l10n.spatialReviewPublicConsequences),
                            if (!_variantsOpened)
                              Padding(
                                padding:
                                    const EdgeInsets.only(top: KubusSpace.s13),
                                child: Text(l10n.spatialReviewVariantsRequired),
                              ),
                            const SizedBox(height: KubusSpace.s34),
                            KubusButton(
                              key: const ValueKey('spatial-review-submit'),
                              form: true,
                              label: l10n.spatialReviewSubmit,
                              onPressed: _busy ||
                                      !_confirmed ||
                                      !_processingConsentConfirmed ||
                                      !_knownOrigin ||
                                      !_isGrantReady(details) ||
                                      !_captureWithinGrant(
                                          details, _captureDate) ||
                                      !_variantsOpened ||
                                      _submittedDigest == null ||
                                      _markerId == null ||
                                      _captureDate == null
                                  ? null
                                  : _submit,
                            ),
                            if (missingReason != null)
                              Padding(
                                padding:
                                    const EdgeInsets.only(top: KubusSpace.s8),
                                child: markers.isEmpty
                                    ? Row(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        children: [
                                          Expanded(
                                              child: Text(
                                                  l10n.spatialReviewNoMarker)),
                                          HomeLink(
                                            l10n.commonOpenMap,
                                            () => Navigator.of(context)
                                                .pushNamed('/explore'),
                                            start: true,
                                          ),
                                        ],
                                      )
                                    : Text(missingReason),
                              ),
                          ],
                        ),
                      ),
                    ),
                ],
              );
    return CreatorUnsavedGuard(
      dirty: _formEdited,
      child: KubusPage(
        title: l10n.spatialReviewWord,
        place: KubusPlace.ar,
        splitFrom: 761,
        slivers: [
          SliverToBoxAdapter(
            child: Align(
              alignment: AlignmentDirectional.topStart,
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 620),
                child: DefaultTextStyle.merge(
                  style: type.body,
                  child: content,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
