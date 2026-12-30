import 'package:flutter/foundation.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/widgets.dart';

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
  const KubusRailPicture({super.key, required this.child});

  final Widget child;

  /// The photograph under [context] has just arrived, with a shape of its own.
  static void arrived(BuildContext context) =>
      context.findAncestorStateOfType<_KubusRailPictureState>()?._ask();

  @override
  State<KubusRailPicture> createState() => _KubusRailPictureState();
}

class _KubusRailPictureState extends State<KubusRailPicture> {
  KubusRailGround? _ground;
  // Its own row of pictures and the page around it.
  List<ScrollPosition> _positions = const [];
  bool _onShow = true;
  bool _asked = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final ground = KubusIslandScope.maybeOf(context)?.railGround;
    if (!identical(ground, _ground)) {
      _leave();
      _ground = ground;
      ground?._mounted.add(this);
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
    _leave();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    _ask();
    return widget.child;
  }
}
