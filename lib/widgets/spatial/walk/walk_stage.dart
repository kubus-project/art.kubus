import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../../../l10n/app_localizations.dart';
import '../../../models/kubus_node_models.dart';
import '../../../providers/kubus_node_provider.dart';
import '../../../services/large_canvas_hold.dart';
import '../../../services/spatial_device_class.dart';
import '../../../services/spatial_web_delivery.dart';
import '../../../services/spatial_web_load_session.dart';
import '../../../utils/kubus_date_format.dart';
import '../../../utils/kubus_family_tokens.dart';
import '../../common/kubus_icon.dart';
import '../../common/kubus_offset_block.dart';
import '../../common/kubus_pointer_shield.dart';
import '../../common/kubus_pressable.dart';
import '../../common/kubus_tap_area.dart';
import '../../glass_components.dart';
import '../../map/map_family_chrome.dart';
import '../../navigation/kubus_inner_steps.dart';
import '../../navigation/kubus_rail_ground.dart';
import 'walk_around_mount.dart';
import 'walk_viewport.dart';

const double _squareGap = 8;
const double _offset = 8;

/// Under this window height (a phone held sideways) the stage is the window.
const double _lowWindow = 520;

/// The least part of the window's height an open stage takes.
const double _stageShare = 0.55;

/// What the column of controls and its margins take at the right edge.
const double _controlInset = 8 + _offset + 48 + 8;

/// The picture and, while [history] is given, the stage in its place with the
/// lines under it. Every decision is here (which file, when to give up, what is
/// said); the viewport below only loads and draws.
class WalkStageFrame extends StatefulWidget {
  const WalkStageFrame({
    required this.picture,
    required this.history,
    required this.title,
    required this.onClose,
    this.control,
    this.source,
    this.closable = true,
    this.showDate = true,
    this.finestLabel,
    this.onShown,
    this.onFinerFailed,
    this.onFailed,
    this.onSuperseded,
    this.words = EdgeInsets.zero,
    this.rail = 0,
    this.beside = 0,
    super.key,
  });

  /// Room beside the lines under the stage, where the picture runs to the
  /// page's edge.
  final EdgeInsets words;

  /// Room of an upright rail over the picture's left edge; the scan stands
  /// clear of it.
  final double rail;

  /// Empty room right of a picture narrower than the page. The control stays on
  /// the picture; the stage takes the room.
  final double beside;

  /// Another stage opened. A closable stage that is told nothing is closed.
  final VoidCallback? onSuperseded;

  /// Private bytes, for a scan that is not public yet.
  final WalkSource? source;

  /// Off where the stage is the page's own subject and there is nothing to
  /// close it back to.
  final bool closable;
  final bool showDate;

  /// Other words for the finer-version line, given the size in megabytes.
  final String Function(String size)? finestLabel;

  /// A variant is on screen.
  final ValueChanged<SpatialVariant>? onShown;

  /// A finer variant could not be shown here. [arrived]: all of its bytes were
  /// here, so the connection is not the reason.
  final void Function(SpatialVariant variant, bool arrived)? onFinerFailed;

  /// Nothing is left on screen: the whole stage failed.
  final VoidCallback? onFailed;

  final Widget picture;

  /// Non-null while the stage is open.
  final ArtworkSpatialHistory? history;
  final String title;
  final VoidCallback onClose;

  /// The control on the picture while the stage is closed.
  final Widget? control;

  @override
  State<WalkStageFrame> createState() => _WalkStageFrameState();
}

class _WalkStageFrameState extends State<WalkStageFrame> {
  final WalkCommands _commands = WalkCommands();
  final FocusNode _focus = FocusNode(debugLabel: 'walk-stage');
  SpatialWebLoadSession? _session;
  ArtworkSpatialCapture? _capture;
  String? _chosen;
  Timer? _timeout;

  /// The load number the viewport was last asked for. It never repeats within
  /// this page, so a late report of a replaced or closed load is dropped.
  int _load = 0;
  int _loaded = 0;
  int _total = 0;

  /// The finer variant on its way while the current one stays on screen.
  SpatialVariant? _finer;
  bool _finerFailed = false;
  bool _asking = false;
  bool _interactive = true;

  /// Set while this stage holds the large canvas on a phone's browser.
  VoidCallback? _releaseCanvas;

  final GlobalKey _room = GlobalKey();

  /// The height of the page's scroll view, when it is less than the window.
  double? _viewport;

  /// The window [_viewport] was measured in.
  Size? _windowSize;

  /// The stage has been brought into view since the window became low.
  bool _broughtIn = false;

  /// In a low window the stage takes all that is visible, so a press that
  /// opens it, or a turn of the phone, has to bring it there.
  void _fitWindow(bool low) {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final room = _room.currentContext;
      if (!mounted || room == null || !_open) {
        _broughtIn = false;
        return;
      }
      // A scroll view with nothing to scroll is only as high as its content,
      // which says nothing about the height there is.
      final scroll = Scrollable.maybeOf(room)?.position;
      final height = scroll != null && scroll.maxScrollExtent > 0
          ? scroll.viewportDimension
          : _viewport;
      if (height != _viewport) {
        setState(() => _viewport = height);
        return;
      }
      if (!low) {
        _broughtIn = false;
      } else if (!_broughtIn) {
        _broughtIn = true;
        // The artist's page opens on its head; only a stage that was opened
        // over a picture is scrolled to.
        if (widget.closable) unawaited(Scrollable.ensureVisible(room));
      }
    });
  }

  /// This stage is the one 3D stage that is open.
  VoidCallback? _releaseStage;

  /// Another stage took over one that cannot close; a press brings it back.
  bool _parked = false;

  /// The load that was given up: its late answers change nothing.
  int? _dropped;

  /// The WebGL context was lost, so "Try again" starts from the light file.
  bool _contextLost = false;

  void _superseded() {
    if (!mounted || !_open) return;
    if (widget.closable) {
      (widget.onSuperseded ?? widget.onClose)();
      return;
    }
    setState(() {
      _end();
      _parked = true;
    });
  }

  /// Holds the canvas exactly while a scan is loading or shown.
  void _syncCanvasHold() {
    final session = _session;
    final drawing = session != null &&
        session.variant != null &&
        session.status != SpatialWebLoadStatus.failed &&
        session.status != SpatialWebLoadStatus.awaitingConsent;
    if (drawing && LargeCanvasHold.applies) {
      _releaseCanvas ??= LargeCanvasHold.acquire();
    } else {
      _releaseCanvas?.call();
      _releaseCanvas = null;
    }
  }

  bool get _open => _session != null;

  @override
  void initState() {
    super.initState();
    _sync();
  }

  @override
  void didUpdateWidget(covariant WalkStageFrame oldWidget) {
    super.didUpdateWidget(oldWidget);
    _sync();
  }

  @override
  void dispose() {
    _timeout?.cancel();
    _releaseCanvas?.call();
    _releaseStage?.call();
    _focus.dispose();
    super.dispose();
  }

  ArtworkSpatialCapture? _pick(ArtworkSpatialHistory? history) =>
      history?.history.where((c) => c.id == _chosen).firstOrNull ??
      history?.current;

  /// Starts, replaces or drops the session to match what the host hands over.
  void _sync() {
    final capture = _parked ? null : _pick(widget.history);
    if (capture == null) {
      if (_open) _end();
      return;
    }
    if (_capture?.id == capture.id &&
        listEquals(
          _capture?.variants.map((v) => v.cid).toList(),
          capture.variants.map((v) => v.cid).toList(),
        )) {
      return;
    }
    final opening = !_open;
    _capture = capture;
    _session = SpatialWebLoadSession(
      capture.content,
      constrained: SpatialDeviceClass.constrained,
    );
    _finer = null;
    _finerFailed = false;
    _contextLost = false;
    if (opening) {
      _releaseStage ??= LargeCanvasHold.claimStage(_superseded);
      _interactive = true;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && _open) _focus.requestFocus();
      });
    }
    if (_session!.variant != null) _begin();
    _syncCanvasHold();
  }

  void _end() {
    _timeout?.cancel();
    _session = null;
    _capture = null;
    _chosen = null;
    _finer = null;
    _finerFailed = false;
    _load++;
    _releaseStage?.call();
    _releaseStage = null;
    _syncCanvasHold();
  }

  /// A new load of the session's (or the finer) variant.
  void _begin() {
    _load++;
    _loaded = 0;
    _total = 0;
    _timeout?.cancel();
    final variant = _finer ?? _session!.variant!;
    final load = _load;
    _timeout = Timer(
      SpatialWebDelivery.loadTimeout(variant),
      () => _onError(load),
    );
  }

  void _onProgress(int load, int loaded, int total) {
    if (!mounted || load != _load || load == _dropped) return;
    setState(() {
      _loaded = loaded;
      _total = total;
    });
  }

  void _onReady(int load) {
    final session = _session;
    if (!mounted || load != _load || load == _dropped || session == null) {
      return;
    }
    _timeout?.cancel();
    final shown = _finer ?? session.variant;
    setState(() {
      final finer = _finer;
      if (finer != null) {
        finer.role == 'spatial_archive'
            ? session.loadArchive()
            : session.loadFullQuality();
        _finer = null;
      }
      session.onLoaded();
      _loaded = 0;
    });
    if (shown != null) widget.onShown?.call(shown);
  }

  void _onError(int load) {
    final session = _session;
    if (!mounted || load != _load || load == _dropped || session == null) {
      return;
    }
    _timeout?.cancel();
    final finer = _finer;
    if (finer != null) {
      // Its download stops, and the viewer never swaps it in.
      _dropped = load;
      _commands.cancel?.call();
      final size = finer.sizeBytes > 0 ? finer.sizeBytes : _total;
      widget.onFinerFailed?.call(finer, size > 0 && _loaded >= size);
    }
    setState(() {
      if (_finer != null) {
        // The scan on screen stays; only the finer file is given up.
        _finer = null;
        _finerFailed = true;
        _loaded = 0;
        return;
      }
      if (session.status == SpatialWebLoadStatus.ready) {
        // A context lost after the fact: the picture comes back.
        session.status = SpatialWebLoadStatus.failed;
        return;
      }
      if (session.onFailed()) _begin();
    });
    if (finer == null && session.status == SpatialWebLoadStatus.failed) {
      widget.onFailed?.call();
    }
    _syncCanvasHold();
  }

  /// Nothing on screen is left, so the whole stage fails, whatever was on
  /// its way.
  void _onContextLost(int load) {
    final session = _session;
    if (!mounted || load != _load || session == null) return;
    _timeout?.cancel();
    _commands.cancel?.call();
    final finer = _finer;
    if (finer != null) widget.onFinerFailed?.call(finer, true);
    setState(() {
      _finer = null;
      _finerFailed = false;
      _contextLost = true;
      _loaded = 0;
      _load++;
      session.status = SpatialWebLoadStatus.failed;
    });
    widget.onFailed?.call();
    _syncCanvasHold();
  }

  /// A session restore is on its way; a second press waits for it.
  bool _restoring = false;

  Future<void> _restore() async {
    final restore = widget.source?.restore;
    if (restore == null) return;
    setState(() => _restoring = true);
    try {
      await restore();
    } catch (_) {
      // The request itself says what is wrong.
    } finally {
      _restoring = false;
      if (mounted) setState(() {});
    }
  }

  Future<void> _retry() async {
    var session = _session;
    if (session == null || _restoring) return;
    await _restore();
    if (!mounted || !identical(session, _session)) return;
    setState(() {
      if (_contextLost) {
        // The device could not hold what it had: begin with the light file.
        session = _session = SpatialWebLoadSession(
          _capture!.content,
          constrained: session!.constrained,
        );
        _contextLost = false;
      } else {
        session!.retry();
      }
      _finer = null;
      if (session!.variant != null) _begin();
    });
    _syncCanvasHold();
  }

  /// The largest viewable variant above the one on screen.
  SpatialVariant? get _finest {
    final session = _session;
    if (session == null || session.status != SpatialWebLoadStatus.ready) {
      return null;
    }
    return session.canOfferArchive ? session.archive : session.fullQuality;
  }

  /// The existing question before a large download.
  Future<bool> _confirm(SpatialVariant variant) async {
    final l = AppLocalizations.of(context)!;
    setState(() => _asking = true);
    final answer = await showKubusDialog<bool>(
      context: context,
      builder: (dialog) => KubusPointerShield(
        child: KubusAlertDialog(
          title: Text(l.walkFinestQuestionTitle),
          content: Text(variant.sizeBytes > 0
              ? l.walkFinestQuestionBody('${_size(variant.sizeBytes)} MB')
              : l.spatialArchiveConfirmBodyUnknownSize),
          actions: <Widget>[
            TextButton(
              onPressed: () => Navigator.of(dialog).pop(false),
              child: Text(l.commonCancel),
            ),
            FilledButton(
              onPressed: () => Navigator.of(dialog).pop(true),
              child: Text(l.walkFinestQuestionLoad),
            ),
          ],
        ),
      ),
    );
    if (mounted) setState(() => _asking = false);
    return mounted && answer == true;
  }

  Future<void> _loadFinest() async {
    final target = _finest;
    final session = _session;
    if (target == null || _asking || _restoring || _finer != null) return;
    if (SpatialWebDelivery.needsConfirmation(
          target,
          constrained: session!.constrained,
        ) &&
        !await _confirm(target)) {
      return;
    }
    await _restore();
    if (!mounted || !identical(session, _session)) return;
    setState(() {
      _finer = target;
      _finerFailed = false;
      _begin();
    });
  }

  /// A variant parked behind a question (a large file is the only one).
  Future<void> _loadPending() async {
    final session = _session;
    final target = session?.pending;
    if (target == null || _asking || _restoring) return;
    if (!await _confirm(target) || !identical(session, _session)) return;
    await _restore();
    if (!mounted || !identical(session, _session)) return;
    setState(() {
      session!.loadPending();
      _begin();
    });
    _syncCanvasHold();
  }

  KeyEventResult _onKey(FocusNode node, KeyEvent event) {
    if (event is KeyUpEvent) return KeyEventResult.ignored;
    final key = event.logicalKey;
    if (key == LogicalKeyboardKey.escape) {
      widget.onClose();
      return KeyEventResult.handled;
    }
    final name = <LogicalKeyboardKey, String>{
      LogicalKeyboardKey.arrowLeft: 'ArrowLeft',
      LogicalKeyboardKey.arrowRight: 'ArrowRight',
      LogicalKeyboardKey.arrowUp: 'ArrowUp',
      LogicalKeyboardKey.arrowDown: 'ArrowDown',
      LogicalKeyboardKey.add: '+',
      LogicalKeyboardKey.numpadAdd: '+',
      LogicalKeyboardKey.equal: '+',
      LogicalKeyboardKey.minus: '-',
      LogicalKeyboardKey.numpadSubtract: '-',
      LogicalKeyboardKey.home: 'Home',
    }[key];
    if (name == null) return KeyEventResult.ignored;
    _commands.key(name);
    _walked();
    return KeyEventResult.handled;
  }

  /// The keyboard is free, or already this stage's.
  bool get _mayTakeFocus {
    final focused = FocusManager.instance.primaryFocus;
    return focused == null || focused is FocusScopeNode || _focus.hasFocus;
  }

  void _walked() {
    if (WalkAroundHost.hasWalked) return;
    setState(() => WalkAroundHost.hasWalked = true);
  }

  static const int _megabyte = 1024 * 1024;

  /// A file's size as the stage states it: whole megabytes, never "0 MB".
  static String _size(int bytes) =>
      '${math.max(1, (bytes / _megabyte).round())}';

  /// Closer, further, start again: a column, or one row where a short
  /// picture has no height for it under Close.
  Widget _moveSquares(AppLocalizations l, {required bool short}) {
    final zoom = <Widget>[
      MapSquare(
        l.mapZoomInTooltip,
        KubusGlyph.add,
        () {
          _commands.zoom(0.8);
          _walked();
        },
        key: const Key('walk-closer'),
      ),
      MapSquare(
        l.mapEmptyZoomOutAction,
        KubusGlyph.minus,
        () {
          _commands.zoom(1.25);
          _walked();
        },
        key: const Key('walk-further'),
      ),
    ];
    final again = MapSquare(
      l.walkStartAgain,
      KubusGlyph.rotate,
      _commands.startAgain,
      key: const Key('walk-again'),
    );
    if (short) {
      return _Squares(row: true, children: <Widget>[...zoom, again]);
    }
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
        _Squares(children: zoom),
        const SizedBox(height: _squareGap + _offset),
        _Squares(children: <Widget>[again]),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context)!;
    final colors = KubusFamilyColors.of(context);
    final type = KubusFamilyType.of(context);
    final session = _session;
    final media = MediaQuery.of(context);
    final window = media.size.height - media.padding.vertical;
    if (media.size != _windowSize) {
      _windowSize = media.size;
      _viewport = null;
    }
    final visible = math.min(window, _viewport ?? window);
    final low = window < _lowWindow;
    // The picture the stage stands in runs under a phone's clock.
    final controlsTop = KubusStatusGround.clear(context, 8);
    if (_open) {
      _fitWindow(low);
    } else {
      _broughtIn = false;
    }
    final status = session?.status;
    final ready = status == SpatialWebLoadStatus.ready;
    final failed = status == SpatialWebLoadStatus.failed;
    final asking = status == SpatialWebLoadStatus.awaitingConsent;
    final loading = status == SpatialWebLoadStatus.loading || _finer != null;

    Widget? stage;
    if (session != null) {
      final showViewport = !failed && !asking && session.variant != null;
      Widget? viewport;
      if (showViewport) {
        final request = WalkViewportRequest(
          content: _capture!.content,
          variant: _finer ?? session.variant!,
          load: _load,
          keepView: _finer != null,
          look: WalkLook(
            ground: colors.ground,
            ink: colors.ink,
            reducedMotion: MediaQuery.disableAnimationsOf(context),
            constrained: session.constrained,
            title: l.walkStageLabel(widget.title),
            left: l.walkPlaceLeft,
            front: l.walkPlaceFront,
            right: l.walkPlaceRight,
            sideInset: low || media.size.width < 600 ? _controlInset : 0,
          ),
          visible: ready,
          interactive: _interactive && !_asking,
          commands: _commands,
          nodeService: context.read<KubusNodeProvider?>()?.service,
          onProgress: _onProgress,
          onReady: _onReady,
          onError: _onError,
          onEscape: widget.onClose,
          onMoved: _walked,
          source: widget.source,
          onContextLost: _onContextLost,
          mayTakeFocus: _mayTakeFocus,
        );
        viewport = KeyedSubtree(
          key: ValueKey<String>('walk-viewport-${_capture!.id}'),
          child: WalkAroundHost.render(request),
        );
      }
      stage = TapRegion(
        onTapOutside: (_) {
          if (ready && _interactive) setState(() => _interactive = false);
        },
        child: Focus(
          focusNode: _focus,
          onKeyEvent: _onKey,
          child: Semantics(
            container: true,
            explicitChildNodes: true,
            label: l.walkStageLabel(widget.title),
            child: Stack(
              fit: StackFit.expand,
              children: <Widget>[
                if (viewport != null)
                  Column(
                    children: <Widget>[
                      Expanded(child: viewport),
                      // The one line under the arc. Its room stays when it
                      // leaves, so the scan is not resized.
                      Visibility(
                        visible: ready,
                        maintainSize: true,
                        maintainAnimation: true,
                        maintainState: true,
                        child: ColoredBox(
                          color: colors.ground,
                          child: SizedBox(
                            width: double.infinity,
                            child: Padding(
                              padding: const EdgeInsets.symmetric(
                                  horizontal: 8, vertical: 4),
                              child: Visibility(
                                visible: !WalkAroundHost.hasWalked,
                                maintainSize: true,
                                maintainAnimation: true,
                                maintainState: true,
                                child: Text(
                                  l.walkDragHint,
                                  key: const Key('walk-hint'),
                                  textAlign: TextAlign.center,
                                  style: type.small,
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                // An idle stage gives gestures back to the page; a tap takes
                // them again.
                if (ready && !_interactive)
                  Positioned.fill(
                    child: KubusPointerShield(
                      child: KubusTapArea(
                        key: const Key('walk-resume'),
                        behavior: HitTestBehavior.opaque,
                        onTap: () {
                          setState(() => _interactive = true);
                          _focus.requestFocus();
                          _commands.focus();
                        },
                      ),
                    ),
                  ),
                if (loading)
                  Positioned(
                    left: 0,
                    right: 0,
                    bottom: 0,
                    child: _ProgressLine(
                      key: const Key('walk-progress'),
                      value:
                          _total > 0 ? (_loaded / _total).clamp(0.0, 1.0) : 0,
                    ),
                  ),
                if (asking)
                  Center(
                    child: _Line(
                      key: const Key('walk-consent'),
                      text: (session.pending?.sizeBytes ?? 0) > 0
                          ? l.walkFinestWithSize(
                              '${_size(session.pending!.sizeBytes)} MB')
                          : l.walkFinest,
                      onPressed:
                          _restoring ? null : () => unawaited(_loadPending()),
                    ),
                  ),
                if (widget.closable)
                  Positioned(
                    top: controlsTop,
                    right: 8 + _offset,
                    child: _Squares(children: <Widget>[
                      MapSquare(
                        l.commonClose,
                        KubusGlyph.close,
                        widget.onClose,
                        key: const Key('walk-close'),
                      ),
                    ]),
                  ),
                if (ready)
                  Positioned(
                    // Under Close, and above the arc strip of the viewer page
                    // and the hint.
                    top: controlsTop + 48 + _offset,
                    left: 0,
                    right: 8 + _offset,
                    bottom: 64 + 8 + MediaQuery.textScalerOf(context).scale(40),
                    child: LayoutBuilder(
                      builder: (context, box) => Align(
                        // Low: right under Close, not far down the stage.
                        alignment:
                            low ? Alignment.topRight : Alignment.bottomRight,
                        child: _moveSquares(l,
                            short: box.maxHeight < 3 * 48 + 2 * _squareGap),
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ),
      );
    }

    final captured = _capture?.capturedAt.toLocal();
    final finest = _finest;
    // A version with no file this device can show is not offered.
    final versions = <ArtworkSpatialCapture>[
      for (final c
          in widget.history?.history ?? const <ArtworkSpatialCapture>[])
        if (WalkAroundHost.canShow(c.content)) c,
    ];
    final column = Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        Stack(
          children: <Widget>[
            // The picture stays until the scan covers it, and comes back the
            // moment the scan cannot be shown.
            _StageRoom(
              key: _room,
              height: _open && low ? visible : null,
              minHeight: _open ? _stageShare * visible : 0,
              child: ExcludeFocus(
                excluding: ready,
                child: ExcludeSemantics(
                  excluding: ready,
                  child: IgnorePointer(
                    ignoring: _open,
                    child: widget.picture,
                  ),
                ),
              ),
            ),
            if (stage != null) ...<Widget>[
              // The picture does not look out beside the scan.
              if (ready && widget.rail > 0)
                Positioned.fill(child: ColoredBox(color: colors.ground)),
              Positioned.fill(left: widget.rail, child: stage),
            ],
            if (widget.control != null)
              Positioned(
                left: math.max(13, widget.rail),
                right: 13 + widget.beside,
                bottom: 13,
                child: Align(
                  alignment: Alignment.bottomRight,
                  child: widget.control,
                ),
              ),
          ],
        ),
        Padding(
          padding: widget.words,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              if (_open && _total + _loaded > 0 && loading)
                _Fact(
                  _total > 0
                      ? l.walkProgress('${_loaded ~/ _megabyte}', _size(_total))
                      : l.walkProgressUnknown('${_loaded ~/ _megabyte}'),
                ),
              if (failed || _finerFailed)
                Padding(
                  key: const Key('walk-failed'),
                  padding: const EdgeInsets.only(top: 8),
                  child: Wrap(
                    spacing: 13,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: <Widget>[
                      Semantics(
                        liveRegion: true,
                        child: Text(
                            _finerFailed ? l.walkFinestFailed : l.walkFailed,
                            style: type.body),
                      ),
                      if (failed && session!.canRetry)
                        _Line(
                          text: l.commonRetry,
                          onPressed: _restoring ? null : _retry,
                        ),
                    ],
                  ),
                ),
              if (finest != null && _finer == null)
                Padding(
                  padding: const EdgeInsets.only(top: 8),
                  child: _Line(
                    key: const Key('walk-finest'),
                    text: _finerFailed
                        ? l.commonRetry
                        : finest.sizeBytes > 0
                            ? (widget.finestLabel ?? l.walkFinestWithSize)(
                                '${_size(finest.sizeBytes)} MB')
                            : l.walkFinest,
                    onPressed:
                        _restoring ? null : () => unawaited(_loadFinest()),
                  ),
                ),
              // A record without a date reads back as the epoch: nothing is claimed.
              if (widget.showDate &&
                  _open &&
                  captured != null &&
                  captured.year > 1970)
                _Fact(
                  l.walkScannedOn(
                      KubusDateFormat.long(captured, locale: l.localeName)),
                  key: const Key('walk-date'),
                ),
              if (_open && versions.length > 1)
                Wrap(
                  spacing: 13,
                  children: <Widget>[
                    for (final capture in versions)
                      _Line(
                        key: Key('walk-version-${capture.id}'),
                        text: l.spatialLibraryVersionLabel(capture.version),
                        selected: capture.id == _capture?.id,
                        onPressed: () => setState(() {
                          _chosen = capture.id;
                          _sync();
                        }),
                      ),
                  ],
                ),
              if (_parked)
                Padding(
                  padding: const EdgeInsets.only(top: 8),
                  child: _Line(
                    key: const Key('walk-reopen'),
                    text: l.walkAroundAction,
                    onPressed: () => setState(() {
                      _parked = false;
                      _sync();
                    }),
                  ),
                ),
            ],
          ),
        ),
      ],
    );
    // Back closes an open stage first, then leaves the page.
    return KubusInnerSteps(
      open: _open && widget.closable,
      onBack: widget.onClose,
      child: column,
    );
  }
}

/// A line of body text under the stage.
class _Fact extends StatelessWidget {
  const _Fact(this.text, {super.key});
  final String text;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(top: 8),
        child: Text(text, style: KubusFamilyType.of(context).body),
      );
}

/// A line of text that does something: underlined, never a pill.
class _Line extends StatelessWidget {
  const _Line({
    required this.text,
    required this.onPressed,
    this.selected,
    super.key,
  });
  final String text;

  /// Null while it waits: the line stays in its place, quiet.
  final VoidCallback? onPressed;
  final bool? selected;

  @override
  Widget build(BuildContext context) {
    final colors = KubusFamilyColors.of(context);
    final body = KubusFamilyType.of(context).body;
    return KubusPressable(
      label: text,
      selected: selected,
      onPressed: onPressed,
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 48),
        child: Align(
          alignment: Alignment.centerLeft,
          widthFactor: 1,
          heightFactor: 1,
          child: Text(
            text,
            style: body.copyWith(
              // One of several scans is a choice; the rest are actions.
              fontWeight: selected == null ? FontWeight.w800 : null,
              color: onPressed == null
                  ? colors.secondary
                  : selected == false
                      ? colors.ink
                      : colors.active,
              decoration: selected == true || onPressed == null
                  ? null
                  : TextDecoration.underline,
              decorationColor: colors.active,
            ),
          ),
        ),
      ),
    );
  }
}

/// The map's control column: flat squares on the 8 px offset block, kept
/// clickable over the viewer's frame.
class _Squares extends StatelessWidget {
  const _Squares({required this.children, this.row = false});
  final List<Widget> children;
  final bool row;

  @override
  Widget build(BuildContext context) => KubusPointerShield(
        child: KubusOffsetBlock(
          depth: _offset,
          child: Flex(
            direction: row ? Axis.horizontal : Axis.vertical,
            mainAxisSize: MainAxisSize.min,
            children: children,
          ),
        ),
      );
}

/// The 3 px ink line filling along the picture's lower edge.
class _ProgressLine extends StatelessWidget {
  const _ProgressLine({required this.value, super.key});
  final double value;

  @override
  Widget build(BuildContext context) {
    final colors = KubusFamilyColors.of(context);
    return SizedBox(
      height: 3,
      child: ColoredBox(
        color: colors.ground,
        child: FractionallySizedBox(
          alignment: Alignment.centerLeft,
          widthFactor: value,
          child: ColoredBox(color: colors.ink),
        ),
      ),
    );
  }
}

/// The picture's place. While a stage is open it can be lower than the picture
/// (which it then cuts) or higher; the picture itself is laid out as ever.
class _StageRoom extends SingleChildRenderObjectWidget {
  const _StageRoom({
    required this.height,
    required this.minHeight,
    required super.child,
    super.key,
  });

  /// The exact height, or null to follow the picture.
  final double? height;
  final double minHeight;

  @override
  _RenderStageRoom createRenderObject(BuildContext context) =>
      _RenderStageRoom(height, minHeight);

  @override
  void updateRenderObject(BuildContext context, _RenderStageRoom room) => room
    ..exact = height
    ..least = minHeight;
}

class _RenderStageRoom extends RenderProxyBox {
  _RenderStageRoom(this._exact, this._least);

  double? _exact;
  double _least;

  set exact(double? value) {
    if (value == _exact) return;
    _exact = value;
    markNeedsLayout();
  }

  set least(double value) {
    if (value == _least) return;
    _least = value;
    markNeedsLayout();
  }

  @override
  void performLayout() {
    child!.layout(constraints, parentUsesSize: true);
    size = constraints.constrain(Size(
      child!.size.width,
      _exact ?? math.max(child!.size.height, _least),
    ));
  }

  @override
  void paint(PaintingContext context, Offset offset) {
    if (child!.size.height <= size.height) {
      layer = null;
      super.paint(context, offset);
      return;
    }
    layer = context.pushClipRect(
      needsCompositing,
      offset,
      Offset.zero & size,
      super.paint,
      oldLayer: layer as ClipRectLayer?,
    );
  }
}
