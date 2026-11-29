import 'dart:async';
import 'dart:typed_data';

import 'package:flutter/material.dart';

import '../../l10n/app_localizations.dart';
import '../../models/spatial_mask_review.dart';
import '../../services/account_identity.dart';
import '../../services/backend_api_service.dart';
import '../../utils/design_tokens.dart';
import '../../widgets/inline_loading.dart';
import '../../widgets/spatial/spatial_account_rebuild.dart';

/// The widest the picture and its decisions go on a wide window. A phone is
/// narrower than this and is unchanged.
const double _maskDetailMaxWidth = 880;

/// A picture the Node refused for the review's state: the set it was asked for,
/// the picture's name and the refusal's code. It is a record, not a string joined
/// with a separator, because a picture's name may hold any character, a `|`
/// included: a joined key would let one picture's record stand for another's.
typedef _PictureRefusal = ({String set, String name, String code});

/// The artist's decision on the blurred areas of one attempt, before it trains.
///
/// The requester's Node masked every face it found and kept the unmasked
/// originals on its own disk. The artist sees the masked copies, outlines every
/// area, and decides: keep an area blurred, show it because it is part of the
/// artwork, or show it because the person whose face it is gave permission.
/// Confirming sends the reduced decisions. Nothing here trains or publishes.
///
/// Images are fetched as bytes through the API client and held in memory only
/// while they are on screen. Nothing is written to disk, and every image is
/// evicted from Flutter's image cache when its widget is disposed.
class ArtworkSpatialMaskReviewScreen extends StatefulWidget {
  const ArtworkSpatialMaskReviewScreen({
    required this.reconstructionId,
    required this.accountKey,
    super.key,
  });

  final String reconstructionId;

  /// The account the opening screen belongs to, passed by that screen. The
  /// review is bound to it, not to whoever holds the session when this route
  /// is built: a switch that began as the route was pushed would otherwise
  /// bind the review to the other account.
  final String accountKey;

  @override
  State<ArtworkSpatialMaskReviewScreen> createState() =>
      _ArtworkSpatialMaskReviewScreenState();
}

class _ArtworkSpatialMaskReviewScreenState
    extends State<ArtworkSpatialMaskReviewScreen>
    with SpatialAccountRebuild<ArtworkSpatialMaskReviewScreen> {
  final _api = BackendApiService();

  /// The account this review opened for. The screen is bound to that account,
  /// not to the session epoch: a token refresh for the same person commits a
  /// new epoch while the review is still theirs, so an epoch check would end a
  /// live review for no reason. Another account, or a sign-out, still ends it.
  ///
  /// The check is what refuses a request. The rebuild from
  /// [SpatialAccountRebuild] is what removes the pictures from the screen.
  late final String _accountKey = widget.accountKey;
  SpatialMaskReviewSet? _set;
  SpatialMaskDecisions? _decisions;
  bool _loading = true;
  bool _busy = false;
  bool _loadFailed = false;
  bool _submitFailed = false;

  /// Set when a refused send sent the artist to read the review again: the
  /// set changed under the decisions, so the choices were cleared. It tells
  /// the artist why their choices are gone. A read clears it, so it stays with
  /// the set it was shown for.
  bool _choicesCleared = false;

  /// Whether the review must be read again once its own session is back. It is
  /// set when the screen holds no set to show: it opened while another account
  /// held the session, or the session moved on while the review was on screen.
  /// A read that failed is not read again by itself: its failure and Retry stay.
  bool _readDue = false;

  /// Counts the reads started. Only the latest read may change the screen. A
  /// read sent before an account change may return the set the Node has since
  /// replaced, and it must not land after the read that followed the change.
  int _readSerial = 0;

  /// The refusal the backend sends, with HTTP 409, when the set the decisions
  /// or a picture names is no longer the set the Node holds.
  static const _setSupersededCode = 'SPATIAL_MASK_REVIEW_SET_SUPERSEDED';

  /// The picture refusals that mean the review changed under the screen (contract
  /// ruling 40): the review is no longer open for decisions, the attempt is being
  /// cancelled, or the picture is gone. Each reads the review again, as a refused
  /// send does.
  static const _reviewNotOpenCode = 'SPATIAL_MASK_REVIEW_STATE_INVALID';
  static const _cancelRequestedCode = 'SPATIAL_RECONSTRUCTION_CANCEL_REQUESTED';
  static const _imageNotFoundCode = 'SPATIAL_MASK_REVIEW_IMAGE_NOT_FOUND';

  /// The detail view of one image, while it is open. Closed with the set it
  /// shows, since its decisions belong to that set alone.
  Route<void>? _detailRoute;

  /// The pictures the Node refused for the review's state. A picture refused again
  /// on the same set, with the same code, before it has loaded on that set is a
  /// repeat: the Node gave that set the same answer already, so another read would
  /// only repeat the refusal and the screen would loop. A picture that has loaded
  /// since is a new event, so its later refusal reads the review again. Every read
  /// other than one a refused picture starts clears these (see [_load]).
  final Set<_PictureRefusal> _pictureRefusals = <_PictureRefusal>{};

  bool get _inSession => mounted && _api.isSessionOfAccount(_accountKey);

  /// Whether requests may be sent and their answers shown. While another
  /// account's switch is being stored, the commit target already names this
  /// account but the live token still belongs to the other one, and a request
  /// sent then would carry that token. Nothing is read or sent until the live
  /// token is this account's too.
  bool get _readable => _inSession && _api.authAccountKey == _accountKey;

  /// Decisions are offered only while the review awaits them, under the
  /// notice this app shows, with images to decide on.
  bool get _reviewable {
    final set = _set;
    return set != null && set.decidable && set.images.isNotEmpty;
  }

  @override
  void initState() {
    super.initState();
    _load();
  }

  /// Reads the review for the screen's own session. Without that session no
  /// read is made: the screen waits, and reads once the session is its own
  /// again (see [onAccountIdentityChanged]).
  ///
  /// [afterPictureRefusal] is set only by a read a refused picture starts (see
  /// [_readAfterPictureRefusal]). Such a read keeps the picture refusals on
  /// record, since they are what stops the next refusal of the same picture from
  /// reading again. Every other read starts them afresh.
  Future<void> _load({bool afterPictureRefusal = false}) async {
    if (!_readable) {
      // Nothing is read for another account's session, so the spinner stops
      // here, rather than waiting for a read that is not coming.
      _readDue = true;
      if (mounted) setState(() => _loading = false);
      return;
    }
    final serial = ++_readSerial;
    _readDue = false;
    // The read in hand replaces what was on screen only when it succeeds. Until
    // then, and after a failed read, nothing from the earlier read is offered:
    // a review the Node has closed must not keep its grid and its send. A
    // refusal sends the artist here, so a failed reread would otherwise leave
    // the decisions that were just refused, ready to send again.
    // Any read the screen starts itself, or the set change asks for, starts the
    // picture refusals afresh (see [afterPictureRefusal]).
    if (!afterPictureRefusal) _pictureRefusals.clear();
    setState(() {
      _loading = true;
      _loadFailed = false;
      _choicesCleared = false;
      // A failed send was made on the decisions this read replaces, so its line
      // goes with them. The send bar shows the line for whatever decisions are on
      // screen, and a read leaves none of the earlier ones there.
      _submitFailed = false;
      _set = null;
      _decisions = null;
    });
    try {
      final set = await _api.getSpatialMaskReview(widget.reconstructionId);
      if (!mounted || serial != _readSerial) return;
      if (!_readable) {
        // A read that ends while another account (or none) holds the session
        // has nothing to show. It counts as failed, so that once the artist's
        // own session is back the screen offers Retry, rather than reporting
        // the review closed. It is not read again on the return by itself: the
        // failure is the answer that was given, and Retry asks again.
        setState(() {
          _readDue = false;
          _loadFailed = true;
        });
        return;
      }
      // A set that awaits decisions but names no usable digest cannot be bound
      // to anything the artist decides, so it is unreadable: the screen offers a
      // retry, and does not say the review is over.
      if (set.unreadable) {
        setState(() => _loadFailed = true);
        return;
      }
      // The decisions take the digest of the set they are made on. A set that
      // is not decidable gets no decisions at all.
      final digest = set.manifestSha256;
      setState(() {
        _set = set;
        _decisions = set.decidable && digest != null
            ? SpatialMaskDecisions(set.images, manifestSha256: digest)
            : null;
      });
    } catch (_) {
      if (mounted && serial == _readSerial) {
        setState(() => _loadFailed = true);
      }
    } finally {
      // The loading flag is the screen's own: it is cleared whatever the session
      // is now, or a superseded switch would return a spinner for good. A read
      // that was superseded leaves the flag to the read that replaced it.
      if (mounted && serial == _readSerial) {
        setState(() => _loading = false);
      }
    }
  }

  /// Runs after each announced change, once the rebuild is queued. A change
  /// that leaves the session with another account, or with none, drops the set
  /// and the decisions made on it: the Node may replace the set while the
  /// session is away, and the decisions must not outlive the set they were made
  /// on. When the session is the screen's own again, a review that was dropped,
  /// or never read, is read now.
  @override
  void onAccountIdentityChanged() {
    if (!mounted) return;
    if (!_readable) {
      setState(() {
        _set = null;
        _decisions = null;
        _readDue = true;
      });
      return;
    }
    if (_readDue) _load();
  }

  /// Image bytes for one tile or detail view. The address is the one the read
  /// gave for this picture, and the set asked for is the set the decisions on
  /// screen were made on, so the picture is asked for that set and no other.
  /// The session is checked on both sides of the request.
  ///
  /// A picture refused because the Node replaced its set is the same case as a
  /// refused send: the review is read again (see [_setSuperseded]). A picture
  /// refused because the review changed state, or the picture is gone, reads the
  /// review again too (see [_readAfterPictureRefusal]). The refusal still reaches
  /// the tile, which shows that the picture could not be loaded.
  Future<Uint8List> _loadImage(
    SpatialMaskReviewImage image, {
    required bool original,
    required SpatialMaskDecisions decisions,
  }) async {
    if (!_readable) throw StateError('Mask review session changed');
    final url = original ? image.originalUrl : image.thumbUrl;
    if (url == null) throw StateError('Mask review picture has no address');
    final reviewSet = decisions.manifestSha256;
    try {
      final bytes = await _api.getSpatialMaskReviewImage(
        widget.reconstructionId,
        url: url,
        kind: original ? 'original' : 'thumb',
        name: image.name,
        reviewSet: reviewSet,
      );
      if (!_readable) throw StateError('Mask review session changed');
      // The Node serves this picture again, so a refusal of it later is a change
      // under the screen, not a repeat (see [_pictureRefusals]). Only this
      // picture's own records go: another picture's name may begin with this one.
      _pictureRefusals.removeWhere(
          (refusal) => refusal.set == reviewSet && refusal.name == image.name);
      return bytes;
    } catch (error) {
      if (_refusedWith(error, 409, _setSupersededCode)) {
        unawaited(_setSuperseded(reviewSet));
      } else {
        final state = _pictureStateRefusal(error);
        if (state != null) {
          unawaited(_readAfterPictureRefusal(decisions, image.name, state));
        }
      }
      rethrow;
    }
  }

  /// A picture refused because the Node replaced the set the decisions were made
  /// on. Once per replaced set: a refusal for a set that is no longer the one on
  /// screen changes nothing, so several pictures refused together read the set
  /// once. The send's own refusal does not come through here: it always reads the
  /// set again (see [_readAfterSetChange]).
  Future<void> _setSuperseded(String refusedSet) async {
    if (!mounted || !_readable || _decisions?.manifestSha256 != refusedSet) {
      return;
    }
    await _readAfterSetChange(refusedSet);
  }

  /// The Node replaced the set the decisions were made on. Those decisions are
  /// dropped and the review is read again, so the artist decides on the set
  /// shown now, and a line says why the choices are gone. An open detail view
  /// closes as well, since it shows decisions that were just dropped.
  ///
  /// A read that gives the refused digest again is not trusted, since the Node
  /// refused that set: the screen then offers a retry rather than looping.
  ///
  /// The busy flag of a send is not touched here. A picture refusal can arrive
  /// while a send is still in flight, and clearing the flag then would let the
  /// artist send twice. The send clears its own flag when its answer comes.
  Future<void> _readAfterSetChange(String refusedSet) async {
    _closeDetail();
    await _load();
    if (!mounted || !_readable) return;
    if (_decisions?.manifestSha256 == refusedSet) {
      setState(() {
        _set = null;
        _decisions = null;
        _loadFailed = true;
      });
    }
    // The choices are gone whatever the read gave, so the line stays.
    setState(() => _choicesCleared = true);
  }

  /// The code of a picture refusal that the review's state caused (ruling 40), or
  /// null for any other error. Callers compare the exact code, never the message.
  String? _pictureStateRefusal(Object error) {
    if (_refusedWith(error, 409, _reviewNotOpenCode)) return _reviewNotOpenCode;
    if (_refusedWith(error, 409, _cancelRequestedCode)) {
      return _cancelRequestedCode;
    }
    if (_refusedWith(error, 404, _imageNotFoundCode)) return _imageNotFoundCode;
    return null;
  }

  /// A picture refused for the review's state reads the review again, exactly as
  /// a refused send does, and then shows what that read says: the closed line
  /// when the review is closed, the pictures when it is still open. Only the
  /// decisions on screen when the refusal came start a read. A refusal that
  /// arrives after a read has already replaced them changes nothing, so several
  /// pictures refused together read the review once.
  ///
  /// An open detail view closes, as it does on a replaced set, because it shows
  /// decisions that the read has just dropped. No line about cleared choices
  /// shows: no set changed, so no choice was dropped for that reason.
  ///
  /// A picture refused again on the same set, with the same code, before it has
  /// loaded on that set is a repeat. The Node has given that answer already, so
  /// the screen offers a retry instead of reading again. A picture that loaded
  /// since is a new event (the review may have changed under the screen), so its
  /// refusal reads the review again. Each picture is recorded when its refusal
  /// arrives, even when a read it started already replaced the grid, so the
  /// pictures refused together in one grid are all repeats in the next one.
  Future<void> _readAfterPictureRefusal(
      SpatialMaskDecisions decisions, String name, String code) async {
    if (!mounted || !_readable) return;
    final repeat = !_pictureRefusals.add((
      set: decisions.manifestSha256,
      name: name,
      code: code,
    ));
    if (!identical(_decisions, decisions)) return;
    _closeDetail();
    if (repeat) {
      setState(() {
        _set = null;
        _decisions = null;
        _loadFailed = true;
      });
      return;
    }
    await _load(afterPictureRefusal: true);
  }

  /// Closes the detail view of one image, if one is open.
  void _closeDetail() {
    final route = _detailRoute;
    _detailRoute = null;
    if (route != null && route.isActive && mounted) {
      Navigator.of(context).removeRoute(route);
    }
  }

  /// Whether the artist may change a decision now. Not while the decisions are
  /// being sent: the Node takes the body as it was sent, so a change made then
  /// would be lost, or refused by the backend once the answer is in.
  bool get _canDecide => !_busy;

  Future<void> _openImage(SpatialMaskReviewImage image) async {
    final decisions = _decisions;
    if (!_readable ||
        !_canDecide ||
        decisions == null ||
        _detailRoute != null) {
      return;
    }
    final route = MaterialPageRoute<void>(
      builder: (_) => _MaskImageDetailScreen(
        image: image,
        decisions: decisions,
        loadImage: (original) =>
            _loadImage(image, original: original, decisions: decisions),
        onChanged: () {
          if (_readable) setState(() {});
        },
        inSession: () => _readable,
        canDecide: () => _canDecide,
      ),
    );
    _detailRoute = route;
    await Navigator.of(context).push<void>(route);
    if (identical(_detailRoute, route)) _detailRoute = null;
    if (_readable) setState(() {});
  }

  Future<void> _send() async {
    final decisions = _decisions;
    if (!_readable || _busy || decisions == null || !decisions.canSend) {
      return;
    }
    final l10n = AppLocalizations.of(context)!;
    final summary = decisions.summary();
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(l10n.spatialMaskReviewSummaryTitle),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(l10n.spatialMaskReviewSummaryBody),
            const SizedBox(height: KubusSpacing.md),
            Text(l10n.spatialMaskReviewSummaryLeftOut(summary.leftOut)),
            Text(l10n.spatialMaskReviewSummaryBlurred(summary.blurred)),
            Text(l10n.spatialMaskReviewSummaryNotAFace(summary.notAFace)),
            Text(l10n.spatialMaskReviewSummaryPermission(summary.permission)),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: Text(l10n.commonCancel),
          ),
          FilledButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: Text(l10n.spatialMaskReviewSubmit),
          ),
        ],
      ),
    );
    // The summary stays open while the session may leave and come back. Leaving
    // drops the set and its decisions (onAccountIdentityChanged), and the return
    // reads the review again, so the decisions made on the earlier read are no
    // longer the ones the screen holds. Only the screen's own decisions may be
    // sent: the Node takes them against the set it holds now.
    if (confirmed != true || !_readable || !identical(decisions, _decisions)) {
      return;
    }
    setState(() {
      _busy = true;
      _submitFailed = false;
    });
    try {
      await _api.submitSpatialMaskReview(
          widget.reconstructionId, decisions.requestBody());
      // The Node has the decisions, so the review is done whatever the session
      // is by now. An account that changed while the request was in flight
      // must not leave this screen on its unavailable state with the decision
      // already made. The screen that opened this one refreshes the attempt
      // only while its own account is signed in.
      if (mounted) Navigator.of(context).pop(true);
    } catch (error) {
      if (!_readable) {
        // The busy flag is this screen's own, so it is cleared even though the
        // refusal is not shown for another account.
        if (mounted) setState(() => _busy = false);
        return;
      }
      // A set the Node replaced refuses the decisions with 409. The choices were
      // made on the set that is gone, so they are dropped, the set is read
      // again, and the line says why (see _readAfterSetChange).
      //
      // A 422 decision-invalid is not a changed set. The backend checks the set
      // digest (409) before it validates any decision, so a decision it refuses
      // with 422 was made on the set the Node holds now. Reading that set again
      // would drop choices the artist made on it, and the same decisions would
      // be refused again, so it is a failed send like any other: the decisions
      // stay and the send can be tried again.
      //
      // Any other 409 says the review is no longer open for these decisions:
      // it was decided elsewhere, it expired, or a cancel was asked. Sending
      // again cannot help, so the review is read again and its closed state
      // shows. Its line is not about a changed set, so none is shown.
      if (_refusedWith(error, 409, _setSupersededCode)) {
        // The send is over, so its busy flag is cleared here, whatever the
        // reread finds. The reread may find the screen already holding another
        // set (an account switch read it again while the send was in flight),
        // and then it must still run and say why the choices are gone: the
        // switch dropped them, and a skipped reread would leave the send bar
        // locked with no explanation.
        setState(() {
          _busy = false;
          _submitFailed = false;
        });
        await _readAfterSetChange(decisions.manifestSha256);
        return;
      }
      if (error is BackendApiRequestException && error.statusCode == 409) {
        setState(() {
          _busy = false;
          _submitFailed = false;
        });
        await _load();
        return;
      }
      setState(() {
        _busy = false;
        // The line describes the decisions this send was made on. A read that
        // replaced them while the send was in flight (a refused picture reads the
        // review again, and so does an account return) leaves the line off the
        // new decisions, which were never sent.
        _submitFailed = identical(decisions, _decisions);
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final scheme = Theme.of(context).colorScheme;
    final decisions = _decisions;
    return Scaffold(
      appBar: AppBar(title: Text(l10n.spatialMaskReviewTitle)),
      body: !_readable
          ? Center(child: Text(l10n.spatialAccountSignInRequired))
          : Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(KubusSpacing.md,
                      KubusSpacing.md, KubusSpacing.md, KubusSpacing.sm),
                  child: Semantics(
                    container: true,
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        color: scheme.surfaceContainerHighest,
                        borderRadius: BorderRadius.circular(KubusRadius.md),
                      ),
                      child: Padding(
                        padding: const EdgeInsets.all(KubusSpacing.md),
                        child: Text(
                          l10n.spatialMaskReviewNotice,
                          style: Theme.of(context).textTheme.titleMedium,
                        ),
                      ),
                    ),
                  ),
                ),
                if (_loading) const InlineLoading(height: 4),
                if (_loadFailed)
                  Padding(
                    padding:
                        const EdgeInsets.symmetric(horizontal: KubusSpacing.md),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Semantics(
                          liveRegion: true,
                          child: Text(l10n.spatialMaskReviewLoadFailed,
                              style: TextStyle(color: scheme.error)),
                        ),
                        TextButton(
                          onPressed: _loading ? null : _load,
                          child: Text(l10n.commonRetry),
                        ),
                      ],
                    ),
                  ),
                if (!_loading && !_loadFailed && !_reviewable)
                  Padding(
                    padding:
                        const EdgeInsets.symmetric(horizontal: KubusSpacing.md),
                    child: Text(_set != null &&
                            _set!.awaitingDecision &&
                            !_set!.noticeIsCurrent
                        ? l10n.spatialMaskReviewNoticeChanged
                        : l10n.spatialMaskReviewClosed),
                  ),
                if (_choicesCleared)
                  Padding(
                    padding:
                        const EdgeInsets.symmetric(horizontal: KubusSpacing.md),
                    child: Semantics(
                      liveRegion: true,
                      child: Text(l10n.spatialMaskReviewChoicesCleared),
                    ),
                  ),
                if (_reviewable && decisions != null) ...[
                  Padding(
                    padding:
                        const EdgeInsets.symmetric(horizontal: KubusSpacing.md),
                    child: Text(l10n.spatialMaskReviewIntro),
                  ),
                  Expanded(
                    // Keyed by the decisions of this read. A read that replaces
                    // the set can land before a frame is drawn, and the tiles
                    // would then keep the pictures of the set they were built
                    // for. A new read always builds its own tiles, so every
                    // picture on screen is the one its set asked for.
                    child: _MaskImageGrid(
                      key: ObjectKey(decisions),
                      images: _set!.images,
                      decisions: decisions,
                      loadThumb: (image) => _loadImage(image,
                          original: false, decisions: decisions),
                      onOpen: _canDecide ? _openImage : null,
                    ),
                  ),
                  _SendBar(
                    decisions: decisions,
                    busy: _busy,
                    submitFailed: _submitFailed,
                    onChanged: () {
                      if (_readable) setState(() {});
                    },
                    onSend: _send,
                  ),
                ],
              ],
            ),
    );
  }
}

/// Whether [error] is the backend's refusal with HTTP [status] and the machine
/// [code]. Callers compare the exact code, never the message.
bool _refusedWith(Object error, int status, String code) =>
    error is BackendApiRequestException &&
    error.statusCode == status &&
    error.apiCode == code;

/// Orders the set as the artist reviews it: images with a flagged area, then
/// images with blurred areas, then the rest. Each group keeps the set's order.
List<SpatialMaskReviewImage> _reviewOrder(List<SpatialMaskReviewImage> images) {
  return [
    for (final rank in const [0, 1, 2])
      for (final image in images)
        if (rank == _reviewRank(image)) image,
  ];
}

int _reviewRank(SpatialMaskReviewImage image) =>
    image.hasFlagged ? 0 : (image.hasRegions ? 1 : 2);

/// The label a tile shows: left out, needs a decision, a count of blurred areas,
/// or none. Counted from the artist's decisions, so it changes as they decide.
String _tileStatus(AppLocalizations l10n, SpatialMaskDecisions decisions,
    SpatialMaskReviewImage image) {
  if (decisions.isLeftOut(image.name)) return l10n.spatialMaskReviewTileLeftOut;
  if (!image.hasRegions) return l10n.spatialMaskReviewTileNone;
  var blurred = 0;
  for (final region in image.regions) {
    final choice = decisions.choiceFor(image, region);
    if (choice == null) return l10n.spatialMaskReviewTileNeedsDecision;
    if (choice.action == SpatialMaskAction.blur) blurred += 1;
  }
  return blurred == 0
      ? l10n.spatialMaskReviewTileNone
      : l10n.spatialMaskReviewTileBlurred(blurred);
}

class _MaskImageGrid extends StatelessWidget {
  const _MaskImageGrid({
    required this.images,
    required this.decisions,
    required this.loadThumb,
    required this.onOpen,
    super.key,
  });

  final List<SpatialMaskReviewImage> images;
  final SpatialMaskDecisions decisions;
  final Future<Uint8List> Function(SpatialMaskReviewImage image) loadThumb;

  /// Null while the artist cannot change a decision: the tiles stay on screen,
  /// labelled, but do not open.
  final void Function(SpatialMaskReviewImage image)? onOpen;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final ordered = _reviewOrder(images);
    return GridView.builder(
      padding: const EdgeInsets.all(KubusSpacing.md),
      gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
        maxCrossAxisExtent: 180,
        mainAxisSpacing: KubusSpacing.sm,
        crossAxisSpacing: KubusSpacing.sm,
        childAspectRatio: 0.8,
      ),
      itemCount: ordered.length,
      itemBuilder: (context, index) {
        final image = ordered[index];
        final status = _tileStatus(l10n, decisions, image);
        return _MaskTile(
          key: ValueKey('mask-tile-${image.name}'),
          label: '${image.input}: $status',
          status: status,
          load: () => loadThumb(image),
          onTap: onOpen == null ? null : () => onOpen!(image),
        );
      },
    );
  }
}

class _MaskTile extends StatelessWidget {
  const _MaskTile({
    required this.label,
    required this.status,
    required this.load,
    required this.onTap,
    super.key,
  });

  final String label;
  final String status;
  final Future<Uint8List> Function() load;

  /// Null when the tile cannot be opened right now.
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Semantics(
      button: true,
      enabled: onTap != null,
      label: label,
      excludeSemantics: true,
      child: InkWell(
        borderRadius: BorderRadius.circular(KubusRadius.sm),
        onTap: onTap,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Expanded(
              child: ClipRRect(
                borderRadius: BorderRadius.circular(KubusRadius.sm),
                child: _SecureImage(
                  load: load,
                  fit: BoxFit.cover,
                  label: label,
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.only(top: KubusSpacing.xs),
              child: Text(
                status,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: theme.textTheme.labelMedium,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// One image whose bytes come from [load]. The bytes live in this state only;
/// dispose evicts them from Flutter's image cache so they outlive the widget
/// for no longer than the screen.
class _SecureImage extends StatefulWidget {
  const _SecureImage({
    required this.load,
    required this.fit,
    required this.label,
    this.filterQuality = FilterQuality.low,
    super.key,
  });

  final Future<Uint8List> Function() load;
  final BoxFit fit;
  final String label;

  /// How the picture is scaled to its frame. Flutter's default for a small
  /// tile; the detail picture asks for more, see its call.
  final FilterQuality filterQuality;

  @override
  State<_SecureImage> createState() => _SecureImageState();
}

class _SecureImageState extends State<_SecureImage> {
  MemoryImage? _image;
  bool _failed = false;

  @override
  void initState() {
    super.initState();
    _start();
  }

  Future<void> _start() async {
    try {
      final bytes = await widget.load();
      if (!mounted) return;
      setState(() => _image = MemoryImage(bytes));
    } catch (_) {
      if (mounted) setState(() => _failed = true);
    }
  }

  @override
  void dispose() {
    final image = _image;
    _image = null;
    if (image != null) PaintingBinding.instance.imageCache.evict(image);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final image = _image;
    final scheme = Theme.of(context).colorScheme;
    if (image == null) {
      final l10n = AppLocalizations.of(context)!;
      // A static placeholder: the image has no motion to wait on.
      return Semantics(
        label: _failed ? l10n.spatialMaskReviewImageFailed : null,
        child: ColoredBox(
          color: scheme.surfaceContainerHighest,
          child: Center(
            child: Icon(
              _failed ? Icons.broken_image_outlined : Icons.image_outlined,
              color: scheme.onSurfaceVariant,
            ),
          ),
        ),
      );
    }
    return Semantics(
      image: true,
      label: widget.label,
      child: Image(
        image: image,
        fit: widget.fit,
        filterQuality: widget.filterQuality,
        gaplessPlayback: true,
        excludeFromSemantics: true,
        errorBuilder: (context, error, stack) => Center(
          child:
              Icon(Icons.broken_image_outlined, color: scheme.onSurfaceVariant),
        ),
      ),
    );
  }
}

/// The bar under the grid: the notice tick, why sending is not yet possible,
/// and the send action.
class _SendBar extends StatelessWidget {
  const _SendBar({
    required this.decisions,
    required this.busy,
    required this.submitFailed,
    required this.onChanged,
    required this.onSend,
  });

  final SpatialMaskDecisions decisions;
  final bool busy;
  final bool submitFailed;
  final VoidCallback onChanged;
  final VoidCallback onSend;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final scheme = Theme.of(context).colorScheme;
    final canSend = !busy && decisions.canSend;
    return SafeArea(
      top: false,
      child: Material(
        color: scheme.surface,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(KubusSpacing.md, KubusSpacing.sm,
              KubusSpacing.md, KubusSpacing.md),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              CheckboxListTile(
                contentPadding: EdgeInsets.zero,
                value: decisions.noticeAccepted,
                onChanged: busy
                    ? null
                    : (value) {
                        decisions.noticeAccepted = value == true;
                        onChanged();
                      },
                title: Text(l10n.spatialMaskReviewNoticeAccept),
              ),
              if (busy) const InlineLoading(height: 4),
              // With every image left out there is nothing left to decide, so the
              // line that asks for decisions would be wrong: it says what the
              // send needs instead.
              if (!decisions.keepsAnyImage)
                Text(l10n.spatialMaskReviewKeepOne,
                    style: Theme.of(context).textTheme.bodySmall)
              else if (!decisions.canSend)
                Text(l10n.spatialMaskReviewUnfinished,
                    style: Theme.of(context).textTheme.bodySmall),
              if (submitFailed)
                Semantics(
                  liveRegion: true,
                  child: Text(l10n.spatialMaskReviewSubmitFailed,
                      style: TextStyle(color: scheme.error)),
                ),
              const SizedBox(height: KubusSpacing.sm),
              FilledButton(
                onPressed: canSend ? onSend : null,
                child: Text(l10n.spatialMaskReviewSubmit),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// One image in full, with its areas outlined and decided below it.
class _MaskImageDetailScreen extends StatefulWidget {
  const _MaskImageDetailScreen({
    required this.image,
    required this.decisions,
    required this.loadImage,
    required this.onChanged,
    required this.inSession,
    required this.canDecide,
  });

  final SpatialMaskReviewImage image;
  final SpatialMaskDecisions decisions;

  /// Bytes for this image: the masked thumbnail, or the unmasked original
  /// (`true`) for an image with areas.
  final Future<Uint8List> Function(bool original) loadImage;
  final VoidCallback onChanged;

  /// Whether the review's session is still the one it opened for, with its live
  /// token. Read when the route is built and when an announcement arrives.
  final bool Function() inSession;

  /// Whether the decisions may change now. Read each time this screen builds.
  /// The review's send bar sits under this route, so a send cannot start while
  /// it is open; the check keeps the controls correct if that ever changes.
  final bool Function() canDecide;

  @override
  State<_MaskImageDetailScreen> createState() => _MaskImageDetailScreenState();
}

class _MaskImageDetailScreenState extends State<_MaskImageDetailScreen> {
  bool _showOriginal = false;
  final Map<int, GlobalKey> _areaKeys = {};

  SpatialMaskReviewImage get _image => widget.image;
  SpatialMaskDecisions get _decisions => widget.decisions;

  @override
  void initState() {
    super.initState();
    AccountIdentity.addListener(_onAccountChanged);
  }

  @override
  void dispose() {
    AccountIdentity.removeListener(_onAccountChanged);
    super.dispose();
  }

  /// This route sits above the review, so the review's own rebuild does not
  /// reach it. Once the account changes, the picture is dropped in this frame,
  /// so its bytes are evicted now and not after the exit animation, and the
  /// route is left. The review behind it shows the unavailable state.
  void _onAccountChanged() {
    if (!mounted || widget.inSession()) return;
    setState(() {});
    Navigator.of(context).maybePop();
  }

  GlobalKey _keyFor(int index) =>
      _areaKeys.putIfAbsent(index, () => GlobalKey());

  void _changed() {
    widget.onChanged();
    if (mounted) setState(() {});
  }

  void _focusArea(int index) {
    final context = _keyFor(index).currentContext;
    if (context == null) return;
    Scrollable.ensureVisible(
      context,
      duration: Duration.zero,
      alignment: 0.2,
    );
  }

  @override
  Widget build(BuildContext context) {
    // Once the session has ended this image must not be painted, nor its
    // title (the file name) shown, while the route is being left.
    if (!widget.inSession()) return const Scaffold(body: SizedBox.shrink());
    final l10n = AppLocalizations.of(context)!;
    final image = _image;
    final leftOut = _decisions.isLeftOut(image.name);
    final canDecide = widget.canDecide();
    final caption = image.isVideoFrame && image.seconds != null
        ? l10n.spatialMaskReviewFrameAt(image.seconds!.round())
        : null;
    return Scaffold(
      appBar: AppBar(title: Text(image.input)),
      body: ListView(
        padding: const EdgeInsets.all(KubusSpacing.md),
        children: [
          // On a wide window the picture and its decisions keep a reading width:
          // the image is not stretched across the window, and the decisions sit
          // directly under it, within reach of the picture they decide on.
          Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: _maskDetailMaxWidth),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (caption != null) Text(caption),
                  if (image.hasRegions) ...[
                    const SizedBox(height: KubusSpacing.sm),
                    SegmentedButton<bool>(
                      segments: [
                        ButtonSegment<bool>(
                          value: false,
                          label: Text(l10n.spatialMaskReviewViewBlurred),
                        ),
                        ButtonSegment<bool>(
                          value: true,
                          label: Text(l10n.spatialMaskReviewViewOriginal),
                        ),
                      ],
                      selected: {_showOriginal},
                      onSelectionChanged: (selection) =>
                          setState(() => _showOriginal = selection.first),
                    ),
                    const SizedBox(height: KubusSpacing.sm),
                  ],
                  // Both pictures are fitted inside this one frame, whose
                  // proportions come from the manifest. An outline is a fraction
                  // of the frame, so it lands on the same part of the picture in
                  // either view. The original is at most 320 px on its long side,
                  // so it is scaled up here: medium filtering keeps that smooth,
                  // where nearest-neighbour would show blocks.
                  AspectRatio(
                    aspectRatio: image.aspectRatio,
                    child: Stack(
                      fit: StackFit.expand,
                      children: [
                        _SecureImage(
                          key: ValueKey('detail-${image.name}-$_showOriginal'),
                          load: () => widget.loadImage(_showOriginal),
                          fit: BoxFit.contain,
                          filterQuality: FilterQuality.medium,
                          label: image.input,
                        ),
                        if (image.hasRegions)
                          Positioned.fill(
                              child: _AreaOverlay(
                            image: image,
                            decisions: _decisions,
                            onTap: _focusArea,
                          )),
                      ],
                    ),
                  ),
                  // The original is low resolution on purpose, so it can look
                  // soft; one plain line says so, and only in that view.
                  if (_showOriginal) ...[
                    const SizedBox(height: KubusSpacing.sm),
                    Text(l10n.spatialMaskReviewOriginalLowResolution),
                  ],
                  const SizedBox(height: KubusSpacing.md),
                  if (!image.hasRegions) Text(l10n.spatialMaskReviewNoRegions),
                  // Every image can be left out, a clean photo or frame too:
                  // the contract gives the choice per image, not only for an
                  // image that has areas.
                  CheckboxListTile(
                    contentPadding: EdgeInsets.zero,
                    value: leftOut,
                    onChanged: canDecide
                        ? (value) {
                            _decisions.setLeftOut(image.name, value == true);
                            _changed();
                          }
                        : null,
                    title: Text(image.isVideoFrame
                        ? l10n.spatialMaskReviewLeaveOutFrame
                        : l10n.spatialMaskReviewLeaveOut),
                  ),
                  for (final region in image.regions)
                    _AreaCard(
                      key: _keyFor(region.index),
                      image: image,
                      region: region,
                      decisions: _decisions,
                      enabled: !leftOut,
                      editable: canDecide,
                      onChanged: _changed,
                    ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// The areas drawn over the image. Each is a labelled button; tapping one
/// scrolls to its decision below.
class _AreaOverlay extends StatelessWidget {
  const _AreaOverlay({
    required this.image,
    required this.decisions,
    required this.onTap,
  });

  final SpatialMaskReviewImage image;
  final SpatialMaskDecisions decisions;
  final void Function(int index) onTap;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final scheme = Theme.of(context).colorScheme;
    return LayoutBuilder(
      builder: (context, constraints) {
        final width = constraints.maxWidth;
        final height = constraints.maxHeight;
        return Stack(
          children: [
            for (final region in image.regions)
              Positioned(
                left: region.box[0] * width,
                top: region.box[1] * height,
                width: (region.box[2] - region.box[0]) * width,
                height: (region.box[3] - region.box[1]) * height,
                child: Semantics(
                  button: true,
                  label: l10n.spatialMaskReviewAreaSemantics(
                    region.index + 1,
                    _areaStatus(l10n, decisions, image, region),
                  ),
                  excludeSemantics: true,
                  child: InkWell(
                    onTap: () => onTap(region.index),
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        border: Border.all(
                          color: _areaColor(decisions, image, region, scheme),
                          width: 2,
                        ),
                      ),
                    ),
                  ),
                ),
              ),
          ],
        );
      },
    );
  }
}

/// Outline colour: an undecided flagged area is the strongest, a shown area the
/// quietest. The status is also in the label and the card, never colour alone.
Color _areaColor(SpatialMaskDecisions decisions, SpatialMaskReviewImage image,
    SpatialMaskRegion region, ColorScheme scheme) {
  // A left-out photo needs no decision, so none of its areas is drawn as one.
  if (decisions.isLeftOut(image.name)) return scheme.onSurfaceVariant;
  final choice = decisions.choiceFor(image, region);
  if (choice == null) return scheme.error;
  return choice.shown ? scheme.onSurfaceVariant : scheme.primary;
}

String _areaStatus(AppLocalizations l10n, SpatialMaskDecisions decisions,
    SpatialMaskReviewImage image, SpatialMaskRegion region) {
  // The same status as the tile: the photo is left out, so the area is too.
  if (decisions.isLeftOut(image.name)) return l10n.spatialMaskReviewTileLeftOut;
  final choice = decisions.choiceFor(image, region);
  if (choice == null) return l10n.spatialMaskReviewTileNeedsDecision;
  return _choiceLabel(l10n, choice.action, flagged: region.flagged);
}

String _choiceLabel(AppLocalizations l10n, SpatialMaskAction action,
    {required bool flagged}) {
  switch (action) {
    case SpatialMaskAction.blur:
      return flagged
          ? l10n.spatialMaskReviewChoiceBlurFlagged
          : l10n.spatialMaskReviewChoiceBlur;
    case SpatialMaskAction.notAFace:
      return l10n.spatialMaskReviewChoiceNotAFace;
    case SpatialMaskAction.permission:
      return l10n.spatialMaskReviewChoicePermission;
  }
}

/// The decision for one area: the three choices, the attestation and the note
/// for a permission choice. A flagged area starts with no choice selected.
class _AreaCard extends StatelessWidget {
  const _AreaCard({
    required this.image,
    required this.region,
    required this.decisions,
    required this.enabled,
    required this.editable,
    required this.onChanged,
    super.key,
  });

  final SpatialMaskReviewImage image;
  final SpatialMaskRegion region;
  final SpatialMaskDecisions decisions;

  /// False while the photo is left out: its areas need no decision.
  final bool enabled;

  /// False while the decisions are being sent. The controls then show the
  /// artist's choices without accepting a change.
  final bool editable;
  final VoidCallback onChanged;

  void _choose(SpatialMaskAction action,
      {bool attested = false, String note = ''}) {
    decisions.choose(image, region, action, attested: attested, note: note);
    onChanged();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final scheme = Theme.of(context).colorScheme;
    final choice = decisions.choiceFor(image, region);
    final permission =
        choice?.action == SpatialMaskAction.permission ? choice : null;
    final status = _areaStatus(l10n, decisions, image, region);
    final title = l10n.spatialMaskReviewAreaTitle(region.index + 1);
    return Padding(
      padding: const EdgeInsets.only(top: KubusSpacing.md),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Semantics(
            header: true,
            child: Text('$title: $status',
                style: Theme.of(context).textTheme.titleSmall),
          ),
          // Only a kept photo's flagged area asks for a decision.
          if (enabled && region.flagged && choice == null)
            Text(l10n.spatialMaskReviewChooseOne,
                style: TextStyle(color: scheme.error)),
          RadioGroup<SpatialMaskAction>(
            groupValue: choice?.action,
            onChanged: (SpatialMaskAction? value) {
              if (enabled && editable && value != null) _choose(value);
            },
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                for (final action in const [
                  SpatialMaskAction.blur,
                  SpatialMaskAction.notAFace,
                  SpatialMaskAction.permission,
                ])
                  RadioListTile<SpatialMaskAction>(
                    contentPadding: EdgeInsets.zero,
                    value: action,
                    enabled: enabled && editable,
                    title: Text(
                        _choiceLabel(l10n, action, flagged: region.flagged)),
                  ),
              ],
            ),
          ),
          if (enabled && permission != null) ...[
            CheckboxListTile(
              contentPadding: EdgeInsets.zero,
              value: permission.attested,
              onChanged: editable
                  ? (value) => _choose(SpatialMaskAction.permission,
                      attested: value == true, note: permission.note)
                  : null,
              title: Text(l10n.spatialMaskReviewAttest),
            ),
            TextFormField(
              key: ValueKey('note-${image.name}-${region.index}'),
              initialValue: permission.note,
              readOnly: !editable,
              maxLength: spatialMaskReviewNoteMaxLength,
              decoration:
                  InputDecoration(labelText: l10n.spatialMaskReviewNote),
              onChanged: (value) => _choose(SpatialMaskAction.permission,
                  attested: permission.attested, note: value),
            ),
          ],
        ],
      ),
    );
  }
}
