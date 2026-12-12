import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';

import '../../utils/kubus_family_tokens.dart';

/// The members of the kubus family, in the order of the family row.
///
/// [rows] are the squares of the approved word marks: `#` is ink, `o` the
/// member's own square. They come from `tool/family/kubus_word_cells.json`,
/// which a test compares them with. The fifth member is drawn as two eyes.
enum KubusFamilyMember {
  kubus('https://kubus.site/', [
    '#.......#..........',
    '#.......#..........',
    '#.#.#.#.##..#.#.###',
    '##..#.#.#.#.#.#.#..',
    '#...#.#.#.#.#.#...#',
    '#.o.##...##..##.###',
  ]),
  art('https://art.kubus.site/', [
    '........#...',
    '........#...',
    '.##..##.##..',
    '#.#.#...#...',
    '#.#.#...#...',
    '.##.#...#..o',
  ]),
  node('https://node.kubus.site/', [
    '..........#......',
    '..........#......',
    '.##..#...##..##..',
    '#.#.#.#.#.#.#.#..',
    '#.#.#.#.#.#.##...',
    '#.#..#..##...##.o',
  ]),
  app('https://app.kubus.site/', [
    '.##.##..##...',
    '#.#.#.#.#.#..',
    '#.#.#.#.#.#..',
    '.##.###.###.o',
    '....#...#....',
    '....#...#....',
  ]),
  sentinel('https://sentinel.kubus.site/', [
    '...........',
    '...........',
    '...........',
    '#####.#####',
    '#.o.#.#.o.#',
    '.###...###.',
  ]);

  const KubusFamilyMember(this.url, this.rows);

  final String url;
  final List<String> rows;

  int get columns => rows.first.length;

  /// The first row with a square in it.
  int get firstRow => rows.indexWhere((row) => row.contains('#'));

  /// What a screen reader and a tooltip say.
  String get label => switch (this) {
        kubus => 'kubus',
        art => 'art.kubus',
        node => 'node.kubus',
        app => 'app.kubus',
        sentinel => 'sentinel.kubus',
      };

  Color color(KubusFamilyColors colors) => switch (this) {
        kubus => colors.kubusMember,
        art => colors.artMember,
        node => colors.nodeMember,
        app => colors.appMember,
        sentinel => colors.sentinelMember,
      };
}

/// One word of the family in its logo squares, with the family burst: the
/// squares leave along the lattice under a pointer, a finger or the keyboard
/// focus and spring home. The numbers are those of the websites' module. The
/// burst and the eyes play under any motion setting (contract section 11).
class KubusFamilyWord extends StatefulWidget {
  const KubusFamilyWord(
    this.member, {
    super.key,
    this.cell = 4,
    this.current = false,
    this.focused = false,
    this.ink,
    this.quiet,
    this.onInk = false,
  });

  final KubusFamilyMember member;

  /// Width of one square.
  final double cell;

  /// The product the person is in: its square keeps the member colour.
  final bool current;

  /// The control around the word has the keyboard focus.
  final bool focused;

  /// Defaults to the ink colour.
  final Color? ink;

  /// The member square at rest. Defaults to the secondary colour.
  final Color? quiet;

  /// The word stands on the island's plate, where the other theme's member
  /// colours are the ones that can be seen.
  final bool onInk;

  static const double shear = 0.5773502692;
  static const double tall = 1.1547005384;

  static Size sizeOf(KubusFamilyMember member, double cell) => Size(
        member.columns * cell,
        (member.columns * shear + (6 - member.firstRow) * tall) * cell,
      );

  @override
  State<KubusFamilyWord> createState() => _KubusFamilyWordState();
}

class _KubusFamilyWordState extends State<KubusFamilyWord>
    with SingleTickerProviderStateMixin {
  late KubusWordBurst _burst = KubusWordBurst(widget.member);
  late final Ticker _ticker;
  final _repaint = ValueNotifier<int>(0);
  Duration _last = Duration.zero;
  Timer? _release;
  _Eyes? _eyes;

  @override
  void initState() {
    super.initState();
    _ticker = createTicker(_tick);
    _syncEyes();
    if (widget.focused) _aimAll();
  }

  void _syncEyes() {
    _eyes?.stop();
    _eyes = null;
    if (widget.member == KubusFamilyMember.sentinel) {
      _eyes = _Eyes(() => _repaint.value++)..start();
    }
  }

  @override
  void didUpdateWidget(KubusFamilyWord old) {
    super.didUpdateWidget(old);
    if (old.member != widget.member) {
      _release?.cancel();
      _ticker.stop();
      _syncEyes();
      _burst = KubusWordBurst(widget.member);
      if (widget.focused) _aimAll();
      return;
    }
    if (old.focused != widget.focused) {
      widget.focused ? _aimAll() : _home();
    }
  }

  @override
  void dispose() {
    _release?.cancel();
    _eyes?.stop();
    _ticker.dispose();
    _repaint.dispose();
    super.dispose();
  }

  void _run() {
    if (_ticker.isActive) return;
    _last = Duration.zero;
    _ticker.start();
  }

  void _aimAll() {
    _burst.aimAll();
    _run();
  }

  void _aim(Offset local) {
    _release?.cancel();
    _burst.aimAt(local / widget.cell);
    _run();
  }

  void _home() {
    if (widget.focused) return _aimAll();
    _burst.home();
    _run();
  }

  void _tick(Duration elapsed) {
    final dt = (elapsed - _last).inMicroseconds / 1e6;
    _last = elapsed;
    if (!_burst.step(dt)) _ticker.stop();
    _repaint.value++;
  }

  @override
  Widget build(BuildContext context) {
    final colors = KubusFamilyColors.of(context);
    return MouseRegion(
      opaque: false,
      onHover: (event) => _aim(event.localPosition),
      onExit: (_) => _home(),
      child: Listener(
        behavior: HitTestBehavior.opaque,
        onPointerDown: (event) => _aim(event.localPosition),
        onPointerMove: (event) => _aim(event.localPosition),
        onPointerCancel: (_) => _home(),
        onPointerUp: (_) {
          _release?.cancel();
          _release = Timer(KubusWordBurst.tapHold, _home);
        },
        child: CustomPaint(
          size: KubusFamilyWord.sizeOf(widget.member, widget.cell),
          painter: _WordPainter(
            burst: _burst,
            eyes: _eyes,
            cell: widget.cell,
            ink: widget.ink ?? colors.ink,
            quiet: widget.quiet ?? colors.secondary,
            member: widget.member.color(
              widget.onInk ? KubusFamilyColors.onInk(context) : colors,
            ),
            current: widget.current,
            repaint: _repaint,
          ),
        ),
      ),
    );
  }
}

/// One square of a word and its spring, in units of one square's width.
class _Square {
  _Square(this.column, this.row, this.isMember);

  final int column;
  final int row;
  final bool isMember;
  late final Offset center;
  late final Offset direction;
  late final double stiffness;
  Offset at = Offset.zero;
  Offset speed = Offset.zero;
  Offset target = Offset.zero;
}

/// The burst of one word, without Flutter around it.
@visibleForTesting
class KubusWordBurst {
  KubusWordBurst(KubusFamilyMember member) : _first = member.firstRow {
    for (var row = 0; row < member.rows.length; row++) {
      for (var column = 0; column < member.columns; column++) {
        final kind = member.rows[row][column];
        if (kind != '.') _squares.add(_Square(column, row, kind == 'o'));
      }
    }
    final size = KubusFamilyWord.sizeOf(member, 1);
    final middle = Offset(size.width / 2, size.height / 2);
    for (final (i, square) in _squares.indexed) {
      square.center = _corner(square) +
          const Offset(
            0.5,
            (KubusFamilyWord.shear + KubusFamilyWord.tall) / 2,
          );
      final out = square.center - middle;
      square.direction =
          _directions.reduce((a, b) => _dot(out, a) >= _dot(out, b) ? a : b);
      final noise = math.sin((i + 1) * 12.9898) * 43758.5453;
      square.stiffness =
          _omega * _omega * (0.88 + 0.24 * (noise - noise.floorToDouble()));
    }
  }

  static const double _omega = 17;
  static const double _zeta = 0.42;
  static const double _sigma = 2.2;
  static const double _floor = 0.35;

  /// How far a square goes at full strength, in squares.
  static const double reach = 0.9;
  static const Duration tapHold = Duration(milliseconds: 420);

  /// The three lines of the logo's lattice, both ways.
  static final List<Offset> _directions = [
    for (final line in const [
      Offset(1, KubusFamilyWord.shear),
      Offset(0, 1),
      Offset(1, KubusFamilyWord.shear - KubusFamilyWord.tall),
    ]) ...[line / line.distance, -line / line.distance],
  ];

  final int _first;
  final List<_Square> _squares = [];

  static double _dot(Offset a, Offset b) => a.dx * b.dx + a.dy * b.dy;

  Offset _corner(_Square square) => Offset(
        square.column.toDouble(),
        square.column * KubusFamilyWord.shear +
            (square.row - _first) * KubusFamilyWord.tall,
      );

  Iterable<Offset> get offsets => _squares.map((square) => square.at);

  void aimAt(Offset point) {
    for (final square in _squares) {
      final far = (square.center - point).distanceSquared;
      final strength =
          _floor + (1 - _floor) * math.exp(-far / (2 * _sigma * _sigma));
      square.target = square.direction * (reach * strength);
    }
  }

  void aimAll() {
    for (final square in _squares) {
      square.target = square.direction * reach;
    }
  }

  void home() {
    for (final square in _squares) {
      square.target = Offset.zero;
    }
  }

  /// Moves every square on by [seconds]. False once all of them are at rest.
  bool step(double seconds) {
    var left = math.min(seconds, 0.064);
    while (left > 0) {
      final dt = math.min(left, 1 / 120);
      left -= dt;
      for (final square in _squares) {
        final damping = 2 * _zeta * math.sqrt(square.stiffness);
        square.speed += ((square.target - square.at) * square.stiffness -
                square.speed * damping) *
            dt;
        square.at += square.speed * dt;
      }
    }
    var moving = false;
    for (final square in _squares) {
      if ((square.target - square.at).distance < 0.002 &&
          square.speed.distance < 0.02) {
        square
          ..at = square.target
          ..speed = Offset.zero;
      } else {
        moving = true;
      }
    }
    return moving;
  }
}

/// The eyes of sentinel look left, ahead and right and blink now and then.
class _Eyes {
  _Eyes(this.changed);

  final VoidCallback changed;
  final _random = math.Random();
  Timer? _glance;
  Timer? _blink;
  int look = 0;
  bool closed = false;

  Duration _between(int from, int to) =>
      Duration(milliseconds: from + _random.nextInt(to - from));

  void start() {
    _nextGlance();
    _nextBlink();
  }

  void stop() {
    _glance?.cancel();
    _blink?.cancel();
  }

  void _nextGlance() => _glance = Timer(_between(600, 2600), () {
        // Every glance moves: ahead from a side one time in three.
        look = look == 0
            ? (_random.nextBool() ? 1 : -1)
            : (_random.nextInt(3) == 0 ? 0 : -look);
        changed();
        _nextGlance();
      });

  void _nextBlink() => _blink = Timer(_between(4000, 8000), () {
        closed = true;
        changed();
        _blink = Timer(const Duration(milliseconds: 130), () {
          closed = false;
          changed();
          _nextBlink();
        });
      });
}

class _WordPainter extends CustomPainter {
  _WordPainter({
    required this.burst,
    required this.eyes,
    required this.cell,
    required this.ink,
    required this.quiet,
    required this.member,
    required this.current,
    required ValueListenable<int> repaint,
  }) : super(repaint: repaint);

  final KubusWordBurst burst;
  final _Eyes? eyes;
  final double cell;
  final Color ink;
  final Color quiet;
  final Color member;
  final bool current;

  @override
  void paint(Canvas canvas, Size size) {
    final inkPath = Path();
    final memberPath = Path();
    var burstNow = 0.0;

    void add(Path path, Offset corner) {
      final at = corner * cell;
      path.addPolygon([
        at,
        at + Offset(cell, cell * KubusFamilyWord.shear),
        at +
            Offset(
              cell,
              cell * (KubusFamilyWord.shear + KubusFamilyWord.tall),
            ),
        at + Offset(0, cell * KubusFamilyWord.tall),
      ], true);
    }

    if (eyes?.closed ?? false) {
      // A blink: one lid line across the middle row of each eye.
      for (final from in const [0, 6]) {
        for (var column = from; column < from + 5; column++) {
          add(
            inkPath,
            Offset(
              column.toDouble(),
              column * KubusFamilyWord.shear + KubusFamilyWord.tall,
            ),
          );
        }
      }
    } else {
      for (final square in burst._squares) {
        burstNow = math.max(burstNow, square.at.distance);
        var corner = burst._corner(square) + square.at;
        if (square.isMember && eyes != null) {
          corner += Offset(1, KubusFamilyWord.shear) * eyes!.look.toDouble();
        }
        add(square.isMember ? memberPath : inkPath, corner);
      }
    }
    canvas
      ..drawPath(inkPath, Paint()..color = ink)
      ..drawPath(
        memberPath,
        Paint()
          ..color = current
              ? member
              : Color.lerp(
                  quiet,
                  member,
                  (burstNow / KubusWordBurst.reach).clamp(0.0, 1.0),
                )!,
      );
  }

  @override
  bool shouldRepaint(_WordPainter old) =>
      old.burst != burst ||
      old.cell != cell ||
      old.ink != ink ||
      old.quiet != quiet ||
      old.member != member ||
      old.current != current;
}
