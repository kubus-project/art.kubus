import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:pointer_interceptor/pointer_interceptor.dart';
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
import '../../common/kubus_pressable.dart';
import '../../map/map_family_chrome.dart';
import 'walk_around_mount.dart';
import 'walk_viewport.dart';

const double _squareGap = 8;
const double _offset = 8;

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
    super.key,
  });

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
    _focus.dispose();
    super.dispose();
  }

  ArtworkSpatialCapture? _pick(ArtworkSpatialHistory? history) =>
      history?.history.where((c) => c.id == _chosen).firstOrNull ??
      history?.current;

  /// Starts, replaces or drops the session to match what the host hands over.
  void _sync() {
    final capture = _pick(widget.history);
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
    if (opening) {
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
    if (!mounted || load != _load) return;
    setState(() {
      _loaded = loaded;
      _total = total;
    });
  }

  void _onReady(int load) {
    final session = _session;
    if (!mounted || load != _load || session == null) return;
    _timeout?.cancel();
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
  }

  void _onError(int load) {
    final session = _session;
    if (!mounted || load != _load || session == null) return;
    _timeout?.cancel();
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
    _syncCanvasHold();
  }

  void _retry() {
    final session = _session;
    if (session == null) return;
    setState(() {
      session.retry();
      _finer = null;
      if (session.variant != null) _begin();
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
    final answer = await showDialog<bool>(
      context: context,
      builder: (dialog) => PointerInterceptor(
        child: AlertDialog(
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
    if (target == null || _asking || _finer != null) return;
    if (SpatialWebDelivery.needsConfirmation(
          target,
          constrained: session!.constrained,
        ) &&
        !await _confirm(target)) {
      return;
    }
    if (!identical(session, _session)) return;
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
    if (target == null || _asking) return;
    if (!await _confirm(target) || !identical(session, _session)) return;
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

  void _walked() {
    if (WalkAroundHost.hasWalked) return;
    setState(() => WalkAroundHost.hasWalked = true);
  }

  static const int _megabyte = 1024 * 1024;

  /// A file's size as the stage states it: whole megabytes, never "0 MB".
  static String _size(int bytes) =>
      '${math.max(1, (bytes / _megabyte).round())}';

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context)!;
    final colors = KubusFamilyColors.of(context);
    final type = KubusFamilyType.of(context);
    final session = _session;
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
                    child: PointerInterceptor(
                      child: GestureDetector(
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
                      onPressed: () => unawaited(_loadPending()),
                    ),
                  ),
                Positioned(
                  top: 8,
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
                    right: 8 + _offset,
                    // Above the arc strip of the viewer page and the hint.
                    bottom: 64 + 8 + MediaQuery.textScalerOf(context).scale(40),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: <Widget>[
                        _Squares(children: <Widget>[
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
                        ]),
                        const SizedBox(height: _squareGap + _offset),
                        _Squares(children: <Widget>[
                          MapSquare(
                            l.walkStartAgain,
                            KubusGlyph.rotate,
                            _commands.startAgain,
                            key: const Key('walk-again'),
                          ),
                        ]),
                      ],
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
    final versions = widget.history?.history ?? const [];
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        Stack(
          children: <Widget>[
            // The picture stays until the scan covers it, and comes back the
            // moment the scan cannot be shown.
            ExcludeFocus(
              excluding: ready,
              child: ExcludeSemantics(
                excluding: ready,
                child: IgnorePointer(
                  ignoring: _open,
                  child: widget.picture,
                ),
              ),
            ),
            if (stage != null) Positioned.fill(child: stage),
            if (widget.control != null)
              Positioned(
                left: 13,
                right: 13,
                bottom: 13,
                child: Align(
                  alignment: Alignment.bottomRight,
                  child: widget.control,
                ),
              ),
          ],
        ),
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
                  child: Text(l.walkFailed, style: type.body),
                ),
                if (failed && session!.canRetry)
                  _Line(text: l.commonRetry, onPressed: _retry),
              ],
            ),
          ),
        if (finest != null && _finer == null)
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: _Line(
              key: const Key('walk-finest'),
              text: finest.sizeBytes > 0
                  ? l.walkFinestWithSize('${_size(finest.sizeBytes)} MB')
                  : l.walkFinest,
              onPressed: () => unawaited(_loadFinest()),
            ),
          ),
        // A record without a date reads back as the epoch: nothing is claimed.
        if (_open && captured != null && captured.year > 1970)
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
      ],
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
  final VoidCallback onPressed;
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
        constraints: const BoxConstraints(minHeight: 44),
        child: Align(
          alignment: Alignment.centerLeft,
          widthFactor: 1,
          heightFactor: 1,
          child: Text(
            text,
            style: body.copyWith(
              color: selected == false ? colors.ink : colors.active,
              decoration: selected == true ? null : TextDecoration.underline,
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
  const _Squares({required this.children});
  final List<Widget> children;

  @override
  Widget build(BuildContext context) => PointerInterceptor(
        child: KubusOffsetBlock(
          depth: _offset,
          child: Column(mainAxisSize: MainAxisSize.min, children: children),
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
