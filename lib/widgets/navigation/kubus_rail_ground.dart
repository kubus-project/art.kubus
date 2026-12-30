import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/widgets.dart';

import '../../utils/kubus_family_tokens.dart';
import 'kubus_island.dart';

/// What lies under the top square of the upright menu, the family square or
/// Back. Over a photograph the square stands on its plate and offset block.
/// On plain ground the plate is the ground itself and only a grey corner
/// would show, so the approved drawings have the sign alone there.
class KubusRailGround extends ChangeNotifier {
  /// Marks the square, so that a picture can be measured against it at every
  /// window size.
  final GlobalKey square = GlobalKey();
  final Set<_KubusRailPictureState> _mounted = {};
  final Set<_KubusRailPictureState> _pictures = {};
  bool _disposed = false;

  bool get isPicture => _pictures.isNotEmpty;

  /// A wider window moves a page without building it again, so the shell asks
  /// for a new look with each of its builds.
  void lookAgain() {
    for (final picture in _mounted) {
      picture._ask();
    }
  }

  bool _liesUnder(RenderBox picture) {
    final box = square.currentContext?.findRenderObject();
    if (box is! RenderBox || !box.hasSize) return false;
    final middle = box.localToGlobal(box.size.center(Offset.zero));
    return _painted(picture)
        .shift(picture.localToGlobal(Offset.zero))
        .contains(middle);
  }

  /// A picture shown whole leaves the page's ground beside it: only what the
  /// photograph itself covers counts.
  static Rect _painted(RenderBox picture) {
    final whole = Offset.zero & picture.size;
    final image = _imageIn(picture);
    final photograph = image?.image;
    if (image == null || photograph == null || !image.hasSize) return whole;
    final room =
        image.localToGlobal(Offset.zero, ancestor: picture) & image.size;
    final fitted = applyBoxFit(
      image.fit ?? BoxFit.scaleDown,
      Size(photograph.width.toDouble(), photograph.height.toDouble()),
      room.size,
    );
    return image.alignment
        .resolve(image.textDirection)
        .inscribe(fitted.destination, room);
  }

  static RenderImage? _imageIn(RenderObject object) {
    if (object is RenderImage) return object;
    RenderImage? found;
    object.visitChildren((child) => found ??= _imageIn(child));
    return found;
  }

  void _set(_KubusRailPictureState picture, bool under) {
    final before = isPicture;
    under ? _pictures.add(picture) : _pictures.remove(picture);
    if (before == isPicture) return;
    if (SchedulerBinding.instance.schedulerPhase ==
        SchedulerPhase.persistentCallbacks) {
      // Never while the shell is being built.
      SchedulerBinding.instance.addPostFrameCallback((_) => _tell());
    } else {
      _tell();
    }
  }

  void _tell() {
    if (!_disposed) notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }
}

/// A photograph that may reach under the upright menu. It tells the menu while
/// its page is on show and the picture has not been scrolled away.
class KubusRailPicture extends StatefulWidget {
  const KubusRailPicture({
    super.key,
    this.photograph = true,
    required this.child,
  });

  /// False for a drawing in the photograph's place: it runs under a phone's
  /// clock as the photograph does, but Back stands on it without a block.
  final bool photograph;
  final Widget child;

  /// The photograph under [context] has just arrived, with a shape of its own.
  static void arrived(BuildContext context) =>
      context.findAncestorStateOfType<_KubusRailPictureState>()?._ask();

  @override
  State<KubusRailPicture> createState() => _KubusRailPictureState();
}

class _KubusRailPictureState extends State<KubusRailPicture> {
  KubusRailGround? _ground;
  _KubusStatusGroundState? _clock;
  // Its own row of pictures and the page around it.
  List<ScrollPosition> _positions = const [];
  bool _onShow = true;
  bool _asked = false;

  /// Only a photograph changes what stands over the menu.
  void _join() {
    final ground = widget.photograph
        ? KubusIslandScope.maybeOf(context)?.railGround
        : null;
    if (identical(ground, _ground)) return;
    _leave();
    _ground = ground;
    ground?._mounted.add(this);
  }

  @override
  void didUpdateWidget(KubusRailPicture oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.photograph != oldWidget.photograph) _join();
  }

  // A picture taken out of the page is still held until the frame ends, and
  // must not be measured any more.
  @override
  void deactivate() {
    _leave();
    _ground = null;
    _clock?._leave(this);
    _clock = null;
    super.deactivate();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _join();
    final clock =
        context.dependOnInheritedWidgetOfExactType<_KubusStatusScope>()?.ground;
    if (!identical(clock, _clock)) {
      _clock?._leave(this);
      _clock = clock;
      clock?._pictures.add(this);
    }
    final positions = <ScrollPosition>[];
    for (var scroll = Scrollable.maybeOf(context);
        scroll != null;
        scroll = Scrollable.maybeOf(scroll.context)) {
      positions.add(scroll.position);
    }
    if (!listEquals(positions, _positions)) {
      _stopFollowing();
      _positions = positions;
      for (final position in positions) {
        position.addListener(_ask);
      }
    }
    // The shell keeps covered pages mounted, without their tickers.
    _onShow = TickerMode.valuesOf(context).enabled;
  }

  void _stopFollowing() {
    for (final position in _positions) {
      position.removeListener(_ask);
    }
  }

  void _leave() {
    _ground?._mounted.remove(this);
    _ground?._set(this, false);
  }

  void _ask() {
    _clock?._look();
    if (_asked || _ground == null) return;
    _asked = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _asked = false;
      if (!mounted) return;
      final box = context.findRenderObject();
      _ground?._set(
        this,
        _onShow && box is RenderBox && box.hasSize && _ground!._liesUnder(box),
      );
    });
    // Asked for between two frames, the look would wait for the next one.
    WidgetsBinding.instance.ensureVisualUpdate();
  }

  @override
  void dispose() {
    _stopFollowing();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    _ask();
    return widget.child;
  }
}

/// The ground under a phone's clock on a page that opens with a photograph.
/// The photograph runs to the window's top edge; where it does not reach, or
/// has been scrolled away, the clock stands on the page's ground, so that no
/// words are read through it.
class KubusStatusGround extends StatefulWidget {
  const KubusStatusGround({super.key, required this.child});

  final Widget child;

  /// How far a control over the photograph stands from the window's top: where
  /// it was drawn, but never under the clock.
  static double clear(BuildContext context, double drawn) => math.max(
        drawn,
        MediaQuery.paddingOf(context).top + KubusSpace.s8,
      );

  @override
  State<KubusStatusGround> createState() => _KubusStatusGroundState();
}

class _KubusStatusGroundState extends State<KubusStatusGround> {
  final Set<_KubusRailPictureState> _pictures = {};
  final ValueNotifier<int> _looks = ValueNotifier<int>(0);

  void _look() => _looks.value++;

  void _leave(_KubusRailPictureState picture) {
    if (_pictures.remove(picture) && mounted) _look();
  }

  @override
  void dispose() {
    _looks.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final bar = MediaQuery.paddingOf(context).top;
    return _KubusStatusScope(
      ground: this,
      child: Stack(
        fit: StackFit.expand,
        children: [
          widget.child,
          if (bar > 0)
            Positioned(
              left: 0,
              right: 0,
              top: 0,
              height: bar,
              child: IgnorePointer(
                child: CustomPaint(
                  key: const Key('status_ground'),
                  painter: _StatusGroundPainter(
                    this,
                    KubusFamilyColors.of(context).ground,
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class _KubusStatusScope extends InheritedWidget {
  const _KubusStatusScope({required this.ground, required super.child});

  final _KubusStatusGroundState ground;

  @override
  bool updateShouldNotify(_KubusStatusScope oldWidget) =>
      !identical(ground, oldWidget.ground);
}

class _StatusGroundPainter extends CustomPainter {
  _StatusGroundPainter(this.ground, this.color) : super(repaint: ground._looks);

  final _KubusStatusGroundState ground;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    var band = Path()..addRect(Offset.zero & size);
    final page = ground.context.findRenderObject();
    if (page is! RenderBox) return;
    for (final picture in ground._pictures) {
      final box = picture.context.findRenderObject();
      if (box is! RenderBox || !box.attached || !box.hasSize) continue;
      final lies = KubusRailGround._painted(box)
          .shift(box.localToGlobal(Offset.zero, ancestor: page));
      if (!lies.overlaps(Offset.zero & size)) continue;
      band = Path.combine(
        PathOperation.difference,
        band,
        Path()..addRect(lies),
      );
    }
    canvas.drawPath(band, Paint()..color = color);
  }

  @override
  bool shouldRepaint(_StatusGroundPainter oldDelegate) =>
      !identical(ground, oldDelegate.ground) || color != oldDelegate.color;
}
