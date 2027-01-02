/// The drawing of every badge, as data: small isometric scenes of boxes, rings,
/// drums, square patterns, gables and face decals. A one to one port of the
/// approved drawing's `models.js` (design/badges-1), with the same coordinates.
///
/// x runs down-right, y down-left, z up. Seen: the left face (+y), the right
/// face (+x) and the top. A point is projected to (x - y) * sqrt(3)/2 and
/// (x + y)/2 - z. Geometry is computed once for each badge and rarity.
library;

import 'dart:math' as math;
import 'dart:ui' show Offset, Rect;

import 'package:flutter/foundation.dart' show visibleForTesting;

/// One painted polygon. [ink] is a colour role: `a` the series colour, `s`
/// stone, `i` ink, `j` grey, `y` gold, with `+` for a top and `-` for a side
/// face.
class BadgeFace {
  const BadgeFace({
    required this.points,
    required this.ink,
    required this.item,
    this.hole,
    this.soft = false,
  });

  final List<Offset> points;
  final List<Offset>? hole;
  final String ink;

  /// A piece of a square pattern: no outline of its own when unpainted.
  final bool soft;

  /// The solid the face belongs to. The first [BadgeGeometry.steps] solids are
  /// the plinth, the lowest first.
  final int item;
}

/// The projected faces of one badge in model units, in painting order.
class BadgeGeometry {
  BadgeGeometry._(this.faces, this.steps, this.bounds);

  final List<BadgeFace> faces;

  /// Steps of the plinth: the rarity.
  final int steps;

  /// The box of all faces, in model units.
  final Rect bounds;
}

/// The height of one step of the plinth and how far each step reaches out.
const double badgeStep = 0.25;
const double _over = 0.21;

/// The steps of the plinth for a rarity as the server sends it.
int badgeSteps(String rarity) => switch (rarity.trim().toLowerCase()) {
      'uncommon' => 2,
      'rare' => 3,
      'epic' || 'exceptional' => 4,
      'legendary' => 5,
      _ => 1,
    };

/// Every badge with a drawing of its own.
@visibleForTesting
final Set<String> drawnBadges = Set<String>.unmodifiable(_models.keys);

final Map<(String, int), BadgeGeometry> _cache = {};

/// The drawing of [code] on a plinth of [steps]. A badge without a drawing of
/// its own stands there as the plain cube.
BadgeGeometry badgeGeometry(String code, int steps) {
  final id = code.trim().toLowerCase();
  final key = _models.containsKey(id) ? id : 'first_discovery';
  final n = steps.clamp(1, 5);
  return _cache.putIfAbsent((key, n), () {
    final scene = _Scene();
    final material = const ['s', 's', 'j', 'i', 'y'][n - 1];
    for (var k = 0; k < n; k++) {
      final o = 0.12 + _over * (n - 1 - k);
      scene.box(
        -o,
        -o,
        -(n - k) * badgeStep,
        2.2 + 2 * o,
        2.2 + 2 * o,
        badgeStep,
        material,
      );
    }
    _models[key]!(scene);
    return scene.project(n);
  });
}

const double _c = 0.8660254037844386;

Offset _project(_P p) => Offset((p.x - p.y) * _c, (p.x + p.y) / 2 - p.z);

class _P {
  const _P(this.x, this.y, this.z);
  final double x;
  final double y;
  final double z;
}

/// A 2D point in the plane of a face.
typedef _Q = (double, double);

class _F {
  _F(this.v, this.c, {this.hole});
  final List<_P> v;
  final List<_P>? hole;
  final String c;
  bool soft = false;
}

class _Item {
  _Item(this.b, this.faces);
  // x0, y0, z0, x1, y1, z1.
  final List<double> b;
  final List<_F> faces;
}

List<T> _stable<T>(List<T> list, double Function(T) key) {
  final indexed = list.indexed.toList()
    ..sort((a, b) {
      final by = key(a.$2).compareTo(key(b.$2));
      return by != 0 ? by : a.$1.compareTo(b.$1);
    });
  return [for (final e in indexed) e.$2];
}

class _Scene {
  final List<_Item> items = [];

  _Item add(List<double> b, List<_F> faces) {
    final item = _Item(b, faces);
    items.add(item);
    return item;
  }

  _Item box(double x, double y, double z, double w, double d, double h,
      [String c = 'a']) {
    final a = x + w, b = y + d, t = z + h;
    return add([
      x,
      y,
      z,
      a,
      b,
      t
    ], [
      _F([_P(x, b, t), _P(a, b, t), _P(a, b, z), _P(x, b, z)], c),
      _F([_P(a, b, t), _P(a, y, t), _P(a, y, z), _P(a, b, z)], '$c-'),
      _F([_P(x, y, t), _P(a, y, t), _P(a, b, t), _P(x, b, t)], '$c+'),
    ]);
  }

  // Decals lie in the plane of a face: on the left face (x,z), on the right
  // face (y,z).
  _Item onLeft(_Item it, List<_Q> pts, String c) {
    final y = it.b[4];
    it.faces.add(_F([for (final (x, z) in pts) _P(x, y, z)], c));
    return it;
  }

  _Item onRight(_Item it, List<_Q> pts, String c) {
    final x = it.b[3];
    it.faces.add(_F([for (final (y, z) in pts) _P(x, y, z)], c));
    return it;
  }

  static List<_Q> _rect(double u, double z, double w, double h) =>
      [(u, z), (u + w, z), (u + w, z + h), (u, z + h)];

  _Item rectL(_Item it, double x, double z, double w, double h, String c) =>
      onLeft(it, _rect(x, z, w, h), c);

  _Item rectR(_Item it, double y, double z, double w, double h, String c) =>
      onRight(it, _rect(y, z, w, h), c);

  _Item discL(_Item it, double x, double z, double r, String c) => onLeft(
        it,
        [
          for (var i = 0; i < 28; i++)
            (
              x + r * math.cos(i * math.pi / 14),
              z + r * math.sin(i * math.pi / 14),
            ),
        ],
        c,
      );

  /// A ring or disc standing up, extruded along y.
  _Item ring(double x, double y, double z, double r, double d, String c,
      [double hole = 0]) {
    const n = 36;
    List<_P> at(double q, double yy) => [
          for (var i = 0; i < n; i++)
            _P(x + q * math.cos(i * 2 * math.pi / n), yy,
                z + q * math.sin(i * 2 * math.pi / n)),
        ];
    final faces = <_F>[];
    void skin(double q, bool inner) {
      final a = at(q, y), b = at(q, y + d);
      for (var i = 0; i < n; i++) {
        final j = (i + 1) % n;
        final al = (i + 0.5) * 2 * math.pi / n;
        final u = math.cos(al), v = math.sin(al);
        if ((u * 0.57735 + v > 0) == inner) continue;
        faces.add(_F(
          [a[i], a[j], b[j], b[i]],
          inner ? 'i' : (v > 0.5 ? '$c+' : '$c-'),
        ));
      }
    }

    if (hole > 0) skin(hole, true);
    skin(r, false);
    faces.add(_F(
      at(r, y + d),
      c,
      hole: hole > 0 ? at(hole, y + d) : null,
    ));
    return add([x - r, y, z - r, x + r, y + d, z + r], faces);
  }

  /// An upright cylinder.
  _Item drum(double x, double y, double z, double r, double h, String c) {
    _P at(double t, double zz) =>
        _P(x + r * math.cos(t), y + r * math.sin(t), zz);
    List<_P> arc(double p, double q, double zz, [int n = 14]) =>
        [for (var i = 0; i <= n; i++) at(p + (q - p) * i / n, zz)];
    const quarter = math.pi / 4;
    final faces = <_F>[
      for (final (p, q, ink) in [
        (-quarter, quarter, '$c-'),
        (quarter, 3 * quarter, c),
      ])
        _F([...arc(p, q, z + h), ...arc(q, p, z)], ink),
      _F(arc(0, 2 * math.pi, z + h, 40), '$c+'),
    ];
    return add([x - r, y - r, z, x + r, y + r, z + h], faces);
  }

  /// A pattern of squares as one solid piece, extruded along y, standing on z.
  _Item cells(List<String> rows, double x, double y, double z, double s,
      double d, String c) {
    bool on(int i, int j) =>
        j >= 0 &&
        j < rows.length &&
        i >= 0 &&
        i < rows[j].length &&
        rows[j][i] == '#';
    final height = rows.length;
    final sides = <_F>[];
    final front = <_F>[];
    final b = y + d;
    for (var j = 0; j < height; j++) {
      for (var i = 0; i < rows[j].length; i++) {
        if (!on(i, j)) continue;
        final x0 = x + i * s,
            x1 = x0 + s,
            z0 = z + (height - 1 - j) * s,
            z1 = z0 + s;
        if (!on(i, j - 1)) {
          sides.add(_F(
              [_P(x0, y, z1), _P(x1, y, z1), _P(x1, b, z1), _P(x0, b, z1)],
              '$c+'));
        }
        if (!on(i + 1, j)) {
          sides.add(_F(
              [_P(x1, b, z1), _P(x1, y, z1), _P(x1, y, z0), _P(x1, b, z0)],
              '$c-'));
        }
        front.add(_F(
            [_P(x0, b, z1), _P(x1, b, z1), _P(x1, b, z0), _P(x0, b, z0)], c));
      }
    }
    final width = rows.map((r) => r.length).reduce(math.max);
    // Sides from the back to the front of the view, then the face.
    final sorted = _stable<_F>(
      sides,
      (f) =>
          f.v.map((v) => v.x).reduce(math.max) +
          f.v.map((v) => v.z).reduce(math.min) * 2,
    );
    return add(
      [x, y, z, x + width * s, b, z + height * s],
      [
        for (final f in [...sorted, ...front]) f..soft = true
      ],
    );
  }

  /// A person, as in the family's own icon: a head and a body.
  void person(double x, double y, double z, double s,
      [String c = 'i', String head = 's']) {
    box(x, y, z, 0.34 * s, 0.26 * s, 0.42 * s, c);
    box(x + 0.07 * s, y + 0.03 * s, z + 0.42 * s, 0.2 * s, 0.2 * s, 0.2 * s,
        head);
  }

  _Item gable(
      double x, double y, double z, double w, double d, double h, String c) {
    final m = x + w / 2, b = y + d, a = x + w;
    return add([
      x,
      y,
      z,
      a,
      b,
      z + h
    ], [
      _F([_P(m, b, z + h), _P(m, y, z + h), _P(a, y, z), _P(a, b, z)], '$c-'),
      _F([_P(x, b, z), _P(x, y, z), _P(m, y, z + h), _P(m, b, z + h)], '$c+'),
      _F([_P(x, b, z), _P(m, b, z + h), _P(a, b, z)], c),
    ]);
  }

  /// Back to front: a solid wholly behind another is painted first.
  BadgeGeometry project(int steps) {
    const e = 1e-6;
    final boxes = [
      for (final item in items)
        () {
          final pts = [
            for (final f in item.faces)
              for (final v in f.v) _project(v),
          ];
          var l = pts.first.dx, t = pts.first.dy, r = l, b = t;
          for (final p in pts) {
            l = math.min(l, p.dx);
            t = math.min(t, p.dy);
            r = math.max(r, p.dx);
            b = math.max(b, p.dy);
          }
          return Rect.fromLTRB(l, t, r, b);
        }(),
    ];
    bool behind(List<double> a, List<double> b) =>
        a[3] <= b[0] + e || a[4] <= b[1] + e || a[5] <= b[2] + e;
    final before = [for (final _ in items) <int>[]];
    for (var i = 0; i < items.length; i++) {
      for (var j = 0; j < items.length; j++) {
        if (i == j) continue;
        final s = boxes[i], t = boxes[j];
        if (s.right <= t.left + e ||
            t.right <= s.left + e ||
            s.bottom <= t.top + e ||
            t.bottom <= s.top + e) {
          continue;
        }
        if (behind(items[i].b, items[j].b) && !behind(items[j].b, items[i].b)) {
          before[j].add(i);
        }
      }
    }
    final order = <int>[];
    final seen = List<bool>.filled(items.length, false);
    void go(int i) {
      if (seen[i]) return;
      seen[i] = true;
      before[i].forEach(go);
      order.add(i);
    }

    for (var i = 0; i < items.length; i++) {
      go(i);
    }
    final faces = <BadgeFace>[
      for (final i in order)
        for (final f in items[i].faces)
          BadgeFace(
            points: List.unmodifiable(f.v.map(_project)),
            hole: f.hole == null
                ? null
                : List.unmodifiable(f.hole!.map(_project)),
            ink: f.c,
            soft: f.soft,
            item: i,
          ),
    ];
    var bounds = boxes.first;
    for (final box in boxes) {
      bounds = bounds.expandToInclude(box);
    }
    return BadgeGeometry._(List.unmodifiable(faces), steps, bounds);
  }
}

const _heart = [
  '.##.##.',
  '#######',
  '#######',
  '.#####.',
  '..###..',
  '...#...',
];
const _bubble = [
  '#######',
  '#######',
  '#######',
  '#######',
  '#######',
  '.##....',
  '.#.....',
];

/// Every model stands on a square of 2.2, its lowest point on z = 0.
final Map<String, void Function(_Scene)> _models = {
  'first_discovery': (s) => s.box(0.45, 0.45, 0, 1.3, 1.3, 1.3),
  'good_eye': (s) {
    s.ring(1.05, 0.86, 0.86, 0.86, 0.5, 'a', 0.4);
    s.box(1.36, 0.92, 1.6, 0.38, 0.38, 0.38, 'i');
  },
  'art_explorer': (s) {
    s.box(1.02, 0.36, 0, 0.12, 0.12, 1.75, 'i');
    s.box(0.36, 1.12, 0, 0.13, 0.13, 0.62, 'i');
    s.box(1.72, 1.12, 0, 0.13, 0.13, 0.62, 'i');
    s.box(0.2, 1.0, 0.56, 1.8, 0.36, 0.12, 'i');
    final b = s.box(0.28, 1.02, 0.68, 1.64, 0.16, 1.3);
    s.rectL(b, 0.4, 0.8, 1.4, 1.06, 's+');
    s.discL(b, 0.82, 1.5, 0.21, 'a');
    s.onLeft(
      b,
      [
        (0.4, 0.8),
        (1.8, 0.8),
        (1.8, 1.5),
        (1.42, 1.24),
        (1.14, 1.42),
        (0.78, 1.0),
        (0.4, 1.12),
      ],
      'i',
    );
  },
  'art_master': (s) {
    for (final (x, y, h, q) in const [
      (0.35, 0.35, 1.75, 0.5),
      (1.5, 0.3, 1.15, 0.44),
      (0.3, 1.45, 0.95, 0.44),
      (0.95, 0.95, 1.35, 0.5),
      (1.55, 1.5, 0.5, 0.46),
    ]) {
      s.box(x + q / 2 - 0.05, y + q / 2 - 0.05, 0, 0.1, 0.1, h, 'i');
      s.box(x, y, h, q, q, q);
    }
  },
  'art_legend': (s) {
    s.box(0, 0, 0, 2.2, 2.2, 0.14, 's');
    var w = s.box(0.14, 0, 0.14, 2.06, 0.14, 1.5);
    for (final (x, p) in const [(0.42, 0.55), (1.22, 0.72)]) {
      s.rectL(w, x, 0.62, p, 0.68, 'i');
      s.rectL(w, x + 0.08, 0.7, p - 0.16, 0.52, 's+');
    }
    s.rectL(w, 0.5, 0.7, 0.22, 0.26, 'a-');
    s.discL(w, 1.58, 0.96, 0.17, 'a+');
    w = s.box(0, 0, 0.14, 0.14, 2.2, 1.5);
    for (final (y, p) in const [(0.34, 0.72), (1.3, 0.6)]) {
      s.rectR(w, y, 0.62, p, 0.68, 'i');
      s.rectR(w, y + 0.08, 0.7, p - 0.16, 0.52, 's+');
    }
    s.onRight(w, [(0.42, 0.7), (0.98, 0.7), (0.7, 1.12)], 'a');
    s.rectR(w, 1.5, 0.82, 0.2, 0.28, 'a-');
    s.box(1.15, 1.15, 0.14, 0.5, 0.5, 0.34, 's');
    s.box(1.24, 1.24, 0.48, 0.32, 0.32, 0.32);
  },
  'art_museum': (s) {
    s.box(0, 0, 0, 2.2, 2.2, 0.12, 's');
    s.box(0.1, 0.1, 0.12, 2.0, 1.98, 0.12, 's');
    final c = s.box(0.24, 0.18, 0.24, 1.72, 1.2, 1.05);
    s.rectL(c, 0.88, 0.24, 0.44, 0.8, 'i');
    s.rectR(c, 0.42, 0.5, 0.26, 0.5, 'i');
    s.rectR(c, 0.88, 0.5, 0.26, 0.5, 'i');
    for (var i = 0; i < 4; i++) {
      s.box(0.2 + i * 0.535, 1.72, 0.24, 0.2, 0.2, 1.05, 's');
    }
    s.box(0.1, 0.1, 1.29, 2.0, 1.92, 0.16);
    final g = s.gable(0.1, 0.1, 1.45, 2.0, 1.92, 0.66, 'a');
    s.discL(g, 1.1, 1.7, 0.13, 's+');
    s.box(1.07, 0.9, 2.11, 0.06, 0.06, 0.62, 'i');
    s.box(1.13, 0.9, 2.41, 0.5, 0.06, 0.32, 'y');
  },
  'street_art_spotter': (s) {
    s.drum(1.1, 1.1, 0, 0.56, 1.3, 'a');
    s.drum(1.1, 1.1, 1.3, 0.42, 0.14, 's');
    s.drum(1.1, 1.1, 1.44, 0.28, 0.3, 'i');
    s.box(1.02, 1.02, 1.74, 0.18, 0.18, 0.12);
  },
  'street_art_scout': (s) {
    final w = s.box(0.1, 0.92, 0, 2.0, 0.36, 1.2, 's');
    for (var r = 0; r < 4; r++) {
      for (var i = 0; i < 4; i++) {
        final x = 0.1 + i * 0.5 + (r.isOdd ? 0.25 : 0);
        if (x + 0.02 < 2.1) s.rectL(w, x, r * 0.3, 0.03, 0.3, 's-');
      }
    }
    for (var r = 1; r < 4; r++) {
      s.rectL(w, 0.1, r * 0.3 - 0.015, 2, 0.03, 's-');
    }
    s.onLeft(
      w,
      [
        (0.35, 0.22),
        (0.62, 0.22),
        (0.78, 0.62),
        (1.0, 0.22),
        (1.24, 0.22),
        (1.4, 0.62),
        (1.56, 0.22),
        (1.84, 0.22),
        (1.52, 1.0),
        (1.28, 1.0),
        (1.12, 0.62),
        (0.9, 1.0),
        (0.66, 1.0),
      ],
      'a',
    );
    s.rectL(w, 1.6, 0.06, 0.07, 0.2, 'a');
  },
  'street_art_curator': (s) {
    final w = s.box(0.06, 0.86, 0, 2.08, 0.44, 1.95);
    s.discL(w, 0.72, 1.32, 0.36, 's+');
    s.onLeft(
      w,
      [
        (0.06, 0),
        (2.14, 0),
        (2.14, 1.2),
        (1.72, 0.86),
        (1.34, 1.12),
        (0.8, 0.42),
        (0.06, 0.7),
      ],
      'i',
    );
    s.box(1.5, 1.62, 0, 0.07, 0.07, 0.95, 's');
    s.box(1.95, 1.62, 0, 0.07, 0.07, 0.95, 's');
    for (var i = 0; i < 4; i++) {
      s.box(1.57, 1.62, 0.14 + i * 0.22, 0.38, 0.07, 0.05, 's');
    }
  },
  'street_art_patron': (s) {
    _Item h(double x, double y, double w, double d, double z, String c) =>
        s.box(x, y, 0, w, d, z, c);
    var a = h(0, 0, 1.0, 1.2, 2.2, 'a');
    for (var r = 0; r < 4; r++) {
      s.rectR(a, 0.3, 0.36 + r * 0.46, 0.22, 0.26, 'i');
    }
    a = h(1.0, 0, 1.2, 1.0, 1.55, 's');
    for (var r = 0; r < 3; r++) {
      for (var i = 0; i < 2; i++) {
        s.rectR(a, 0.16 + i * 0.42, 0.26 + r * 0.42, 0.2, 0.24, 'i');
      }
    }
    s.onLeft(a, [(1.0, 0), (2.2, 0), (2.2, 0.5), (1.0, 1.3)], 'a');
    a = h(0, 1.2, 1.0, 1.0, 1.3, 'a');
    s.discL(a, 0.5, 0.78, 0.3, 's+');
    s.onLeft(a, [(0, 0), (1, 0), (1, 0.7), (0.6, 0.3), (0, 0.52)], 'i');
    s.onRight(
      a,
      [(1.2, 0), (2.2, 0), (2.2, 0.7), (1.7, 1.0), (1.2, 0.4)],
      'i',
    );
    s.person(1.5, 1.6, 0, 0.9, 'i', 's');
  },
  'first_ar_view': (s) {
    final p = s.box(0.35, 0.62, 0, 1.16, 0.16, 1.9, 'i');
    s.rectL(p, 0.43, 0.1, 1.0, 1.7, 'a+');
    s.rectL(p, 0.55, 0.24, 0.14, 0.14, 's+');
    s.box(0.72, 1.05, 0.5, 0.72, 0.72, 0.72);
  },
  'ar_enthusiast': (s) {
    const t = 0.11, e = 2.0, o = 0.1;
    s.box(0.6, 0.6, 0.62, 1, 1, 1);
    for (final (y, z) in const [
      (0.0, 0.0),
      (e - t, 0.0),
      (0.0, e - t),
      (e - t, e - t)
    ]) {
      s.box(o + t, o + y, z, e - 2 * t, t, t, 'i');
    }
    for (final (x, z) in const [
      (0.0, 0.0),
      (e - t, 0.0),
      (0.0, e - t),
      (e - t, e - t)
    ]) {
      s.box(o + x, o + t, z, t, e - 2 * t, t, 'i');
    }
    for (final x in const [0.0, e - t]) {
      for (final y in const [0.0, e - t]) {
        s.box(o + x, o + y, 0, t, t, e, 'i');
      }
    }
  },
  'ar_pro': (s) {
    s.box(0.08, 0.5, 0, 0.32, 0.4, 2.05);
    s.box(1.8, 0.5, 0, 0.32, 0.4, 2.05);
    s.box(0.08, 0.5, 2.05, 2.04, 0.4, 0.32);
    s.box(0.4, 0.52, 0, 1.4, 0.06, 2.05, 'i');
    s.box(0.5, 0.9, 0, 1.2, 0.42, 0.66, 's');
    s.box(0.5, 1.32, 0, 1.2, 0.42, 0.44, 's');
    s.box(0.5, 1.74, 0, 1.2, 0.42, 0.22, 's');
    s.box(0.72, 0.92, 0.86, 0.76, 0.76, 0.76);
  },
  'first_like': (s) => s.cells(_heart, 0.4, 0.86, 0, 0.23, 0.46, 'a'),
  'first_comment': (s) => s.cells(_bubble, 0.3, 0.88, 0, 0.23, 0.42, 'a'),
  'first_post': (s) {
    s.box(0.3, 0.95, 0, 0.14, 0.14, 1.8, 'i');
    s.box(1.76, 0.95, 0, 0.14, 0.14, 1.8, 'i');
    final b = s.box(0.2, 1.09, 0.55, 1.8, 0.14, 1.2);
    s.rectL(b, 0.36, 0.72, 0.62, 0.86, 's+');
    s.rectL(b, 0.45, 1.16, 0.44, 0.3, 'i');
    s.rectL(b, 0.45, 0.98, 0.44, 0.07, 's-');
    s.rectL(b, 0.45, 0.84, 0.28, 0.07, 's-');
    s.rectL(b, 1.14, 1.02, 0.68, 0.56, 's+');
    s.rectL(b, 1.24, 1.32, 0.48, 0.07, 's-');
    s.rectL(b, 1.24, 1.16, 0.36, 0.07, 's-');
  },
  'commentator': (s) {
    s.cells(_bubble, 0.1, 0.2, 0.95, 0.17, 0.3, 's');
    s.cells(_bubble, 0.95, 0.75, 0.45, 0.17, 0.3, 'a');
    s.cells(_bubble, 0.1, 1.45, 0, 0.17, 0.3, 'i');
    s.box(0.2, 0.25, 0, 0.12, 0.12, 0.95, 'i');
    s.box(1.17, 0.8, 0, 0.12, 0.12, 0.45, 'i');
  },
  'popular_creator': (s) {
    final b = s.box(0.05, 0.2, 0, 2.1, 0.2, 2.1, 'i');
    const q = 0.21;
    for (var j = 0; j < _heart.length; j++) {
      for (var i = 0; i < _heart[j].length; i++) {
        if (_heart[j][i] == '#') {
          s.rectL(
              b, 0.365 + i * q, 0.62 + (5 - j) * q, q + 0.004, q + 0.004, 'a');
        }
      }
    }
    for (final f in b.faces.skip(3)) {
      f.soft = true;
    }
    s.person(0.1, 1.45, 0, 1.75, 'a');
    s.person(0.8, 1.45, 0, 1.75, 's', 'i');
    s.person(1.5, 1.45, 0, 1.75, 'a');
  },
  'influencer': (s) {
    s.box(1.0, 0.95, 0, 0.18, 0.18, 1.1, 'i');
    s.cells(_heart, 0.5, 0.75, 1.1, 0.17, 0.5, 'a');
    s.box(0.4, 1.0, 0.5, 0.6, 0.1, 0.1, 'i');
    s.cells(_heart, -0.02, 1.3, 0.42, 0.115, 0.3, 'a');
    s.box(1.18, 1.0, 0.3, 0.55, 0.1, 0.1, 'i');
    s.cells(_heart, 1.4, 1.15, 0.3, 0.115, 0.3, 'a');
  },
  'community_builder': (s) {
    s.person(0.12, 0.1, 0, 1.9, 'a');
    s.person(0.8, 0.1, 0, 1.9, 's', 'a');
    s.person(1.48, 0.1, 0, 1.9, 'a');
    s.box(-0.05, 0.86, 0.5, 2.3, 0.6, 0.14, 's');
    s.box(0.05, 0.96, 0, 0.14, 0.4, 0.5, 's');
    s.box(2.0, 0.96, 0, 0.14, 0.4, 0.5, 's');
    s.box(0.35, 1.02, 0.64, 0.26, 0.26, 0.16);
    s.box(1.0, 1.02, 0.64, 0.22, 0.22, 0.3, 'y');
    s.box(1.62, 1.02, 0.64, 0.26, 0.26, 0.16);
    s.person(0.45, 1.7, 0, 1.5, 's', 'a');
    s.person(1.25, 1.7, 0, 1.5, 'a');
  },
  'event_attendee': (s) {
    s.box(0.5, 0.9, 0, 0.14, 0.14, 2.2, 'i');
    final f = s.box(0.64, 0.92, 1.2, 1.2, 0.1, 0.95);
    s.discL(f, 1.24, 1.68, 0.2, 's+');
  },
  'gallery_visitor': (s) {
    s.box(0.3, 0.6, 0, 0.24, 0.3, 1.9);
    s.box(1.66, 0.6, 0, 0.24, 0.3, 1.9);
    s.box(0.3, 0.6, 1.9, 1.6, 0.3, 0.24);
    s.box(0.54, 0.62, 0, 1.12, 0.08, 1.9, 'i');
    s.person(0.86, 1.3, 0, 1.7, 's', 'a');
  },
  'workshop_participant': (s) {
    s.box(0.1, 0.4, 0.62, 2.0, 1.1, 0.13);
    for (final (x, y) in const [
      (0.14, 0.44),
      (1.92, 0.44),
      (0.14, 1.34),
      (1.92, 1.34),
    ]) {
      s.box(x, y, 0, 0.13, 0.13, 0.62, 'i');
    }
    s.box(0.3, 0.6, 0.75, 0.44, 0.44, 0.44, 's');
    s.box(0.88, 0.66, 0.75, 0.3, 0.3, 0.3);
    s.box(1.5, 0.6, 0.75, 0.08, 0.08, 0.7, 'i');
    s.box(1.3, 0.58, 1.45, 0.48, 0.12, 0.16, 'i');
  },
};
