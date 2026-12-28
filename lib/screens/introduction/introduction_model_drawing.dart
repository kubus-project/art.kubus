import 'dart:math' as math;

import 'package:art_kubus/utils/kubus_badge_palette.dart';
import 'package:art_kubus/widgets/achievement/badge_drawing.dart';
import 'package:flutter/material.dart';

/// Draws the two introduction scenes from `hello-1/models.js` locally.
///
/// The shared badge registry contains different models for the same roles, so
/// these two scenes stay in the introduction and never change map markers.
class IntroductionModelDrawing extends StatelessWidget {
  const IntroductionModelDrawing({
    super.key,
    required this.id,
    required this.code,
    required this.category,
    required this.steps,
    required this.unit,
    required this.earned,
    this.arriving = false,
  });

  final String id;
  final String code;
  final String category;
  final int steps;
  final double unit;
  final bool earned;
  final bool arriving;

  static Size sizeFor(
    String id,
    String code,
    int steps,
    double unit,
    bool earned,
  ) {
    final geometry = _introGeometry(id, steps);
    if (geometry == null) {
      return BadgeDrawing.sizeFor(code, steps, unit, earned);
    }
    final shadow = earned ? math.max(3.0, unit * 0.2).toDouble() : 0.0;
    return Size(
      geometry.bounds.width * unit + 6.0 + shadow,
      geometry.bounds.height * unit + 6.0 + shadow,
    );
  }

  @override
  Widget build(BuildContext context) {
    final geometry = _introGeometry(id, steps);
    if (geometry == null) {
      return BadgeDrawing(
        code: code,
        category: category,
        steps: steps,
        unit: unit,
        earned: earned,
        arriving: arriving,
      );
    }
    final size = sizeFor(id, code, steps, unit, earned);
    return SizedBox.fromSize(
      size: size,
      child: CustomPaint(
        size: size,
        painter: _IntroductionScenePainter(
          geometry: geometry,
          category: category,
          unit: unit,
          earned: earned,
          dark: Theme.of(context).brightness == Brightness.dark,
        ),
      ),
    );
  }
}

_BuiltIntroductionScene? _introGeometry(String id, int steps) {
  if (id != 'look' && id != 'make') return null;
  final level = steps.clamp(1, 5).toInt();
  return _sceneCache.putIfAbsent(
    (id, level),
    () => _buildScene(id, level),
  );
}

const double _projection = 0.8660254037844386;
const double _badgeStep = 0.25;
const double _plinthOverhang = 0.21;
const double _pad = 3;

final Map<(String, int), _BuiltIntroductionScene> _sceneCache = {};

_BuiltIntroductionScene _buildScene(String id, int steps) {
  final scene = _IntroductionScene();
  final material = const ['s', 's', 'j', 'i', 'y'][steps - 1];
  for (var index = 0; index < steps; index++) {
    final overhang = 0.12 + _plinthOverhang * (steps - 1 - index);
    scene.box(
      -overhang,
      -overhang,
      -(steps - index) * _badgeStep,
      2.2 + 2 * overhang,
      2.2 + 2 * overhang,
      _badgeStep,
      material,
    );
  }

  if (id == 'look') {
    scene.box(0.3, 0.3, 0, 0.13, 0.13, 1.0, 'i');
    scene.box(1.72, 0.3, 0, 0.13, 0.13, 1.0, 'i');
    final board = scene.box(0.12, 0.42, 0.62, 1.94, 0.16, 1.5, 'i');
    scene.rectLeft(board, 0.24, 0.74, 1.7, 1.26, 's+');
    scene.discLeft(board, 0.62, 1.62, 0.17, 'a');
    scene.leftFace(
      board,
      const <Offset>[
        Offset(0.24, 0.74),
        Offset(1.94, 0.74),
        Offset(1.94, 1.5),
        Offset(1.5, 1.15),
        Offset(1.15, 1.42),
        Offset(0.7, 0.98),
        Offset(0.24, 1.15),
      ],
      'a',
    );
    scene.person(0.78, 1.5, 0, 1.9, 'a', 'i');
  } else {
    final wall = scene.box(0.06, 0.3, 0, 2.08, 0.4, 1.95, 'a');
    scene.discLeft(wall, 0.7, 1.36, 0.32, 's+');
    scene.leftFace(
      wall,
      const <Offset>[
        Offset(0.06, 0),
        Offset(2.14, 0),
        Offset(2.14, 1.2),
        Offset(1.72, 0.86),
        Offset(1.34, 1.12),
        Offset(0.8, 0.42),
        Offset(0.06, 0.7),
      ],
      'i',
    );
    scene.box(1.52, 1.0, 0, 0.07, 0.07, 1.35, 's');
    scene.box(1.98, 1.0, 0, 0.07, 0.07, 1.35, 's');
    for (var index = 0; index < 4; index++) {
      scene.box(1.59, 1.0, 0.14 + index * 0.22, 0.38, 0.07, 0.05, 's');
    }
    scene.person(0.62, 1.45, 0, 1.9, 's', 'i');
  }
  return scene.finish();
}

class _IntroductionScene {
  final List<_SceneItem> _items = <_SceneItem>[];

  _SceneItem box(
    double x,
    double y,
    double z,
    double width,
    double depth,
    double height,
    String ink,
  ) {
    final right = x + width;
    final back = y + depth;
    final top = z + height;
    return _add(
      <double>[x, y, z, right, back, top],
      <_SceneFace>[
        _face(<_Point3>[
          _Point3(x, back, top),
          _Point3(right, back, top),
          _Point3(right, back, z),
          _Point3(x, back, z),
        ], ink),
        _face(<_Point3>[
          _Point3(right, back, top),
          _Point3(right, y, top),
          _Point3(right, y, z),
          _Point3(right, back, z),
        ], '$ink-'),
        _face(<_Point3>[
          _Point3(x, y, top),
          _Point3(right, y, top),
          _Point3(right, back, top),
          _Point3(x, back, top),
        ], '$ink+'),
      ],
    );
  }

  _SceneFace _face(List<_Point3> points, String ink) => _SceneFace(<Offset>[
        for (final point in points)
          Offset(
            (point.x - point.y) * _projection,
            (point.x + point.y) / 2 - point.z,
          ),
      ], ink);

  _SceneItem _add(List<double> bounds, List<_SceneFace> faces) {
    final item = _SceneItem(bounds, faces);
    _items.add(item);
    return item;
  }

  void rectLeft(
    _SceneItem item,
    double x,
    double z,
    double width,
    double height,
    String ink,
  ) {
    leftFace(
      item,
      <Offset>[
        Offset(x, z),
        Offset(x + width, z),
        Offset(x + width, z + height),
        Offset(x, z + height),
      ],
      ink,
    );
  }

  void leftFace(_SceneItem item, List<Offset> points, String ink) {
    final y = item.bounds[4];
    item.faces.add(
      _face(<_Point3>[
        for (final point in points) _Point3(point.dx, y, point.dy),
      ], ink),
    );
  }

  void discLeft(
    _SceneItem item,
    double x,
    double z,
    double radius,
    String ink,
  ) {
    leftFace(
      item,
      <Offset>[
        for (var index = 0; index < 28; index++)
          Offset(
            x + radius * math.cos(index * math.pi / 14),
            z + radius * math.sin(index * math.pi / 14),
          ),
      ],
      ink,
    );
  }

  void person(
    double x,
    double y,
    double z,
    double scale,
    String bodyInk,
    String headInk,
  ) {
    box(x, y, z, 0.34 * scale, 0.26 * scale, 0.42 * scale, bodyInk);
    box(
      x + 0.07 * scale,
      y + 0.03 * scale,
      z + 0.42 * scale,
      0.2 * scale,
      0.2 * scale,
      0.2 * scale,
      headInk,
    );
  }

  _BuiltIntroductionScene finish() {
    final screenBounds = <Rect>[
      for (final item in _items)
        Rect.fromLTRB(
          item.faces
              .expand((face) => face.points)
              .map((point) => point.dx)
              .reduce((a, b) => math.min(a, b).toDouble()),
          item.faces
              .expand((face) => face.points)
              .map((point) => point.dy)
              .reduce((a, b) => math.min(a, b).toDouble()),
          item.faces
              .expand((face) => face.points)
              .map((point) => point.dx)
              .reduce((a, b) => math.max(a, b).toDouble()),
          item.faces
              .expand((face) => face.points)
              .map((point) => point.dy)
              .reduce((a, b) => math.max(a, b).toDouble()),
        ),
    ];
    final before = <List<int>>[
      for (var index = 0; index < _items.length; index++) <int>[],
    ];
    bool behind(List<double> a, List<double> b) =>
        a[3] <= b[0] + 1e-6 || a[4] <= b[1] + 1e-6 || a[5] <= b[2] + 1e-6;

    for (var first = 0; first < _items.length; first++) {
      for (var second = 0; second < _items.length; second++) {
        if (first == second) continue;
        final a = screenBounds[first];
        final b = screenBounds[second];
        if (a.right <= b.left + 1e-6 ||
            b.right <= a.left + 1e-6 ||
            a.bottom <= b.top + 1e-6 ||
            b.bottom <= a.top + 1e-6) {
          continue;
        }
        if (behind(_items[first].bounds, _items[second].bounds) &&
            !behind(_items[second].bounds, _items[first].bounds)) {
          before[second].add(first);
        }
      }
    }

    final ordered = <int>[];
    final seen = List<bool>.filled(_items.length, false);
    void visit(int index) {
      if (seen[index]) return;
      seen[index] = true;
      for (final predecessor in before[index]) {
        visit(predecessor);
      }
      ordered.add(index);
    }

    for (var index = 0; index < _items.length; index++) {
      visit(index);
    }
    final faces = <_SceneFace>[
      for (final index in ordered) ..._items[index].faces,
    ];
    final allPoints = faces.expand((face) => face.points).toList();
    final left = allPoints
        .map((point) => point.dx)
        .reduce((a, b) => math.min(a, b).toDouble());
    final top = allPoints
        .map((point) => point.dy)
        .reduce((a, b) => math.min(a, b).toDouble());
    final right = allPoints
        .map((point) => point.dx)
        .reduce((a, b) => math.max(a, b).toDouble());
    final bottom = allPoints
        .map((point) => point.dy)
        .reduce((a, b) => math.max(a, b).toDouble());
    return _BuiltIntroductionScene(
      faces,
      Rect.fromLTRB(left, top, right, bottom),
    );
  }
}

class _BuiltIntroductionScene {
  const _BuiltIntroductionScene(this.faces, this.bounds);

  final List<_SceneFace> faces;
  final Rect bounds;
}

class _Point3 {
  const _Point3(this.x, this.y, this.z);

  final double x;
  final double y;
  final double z;
}

class _SceneItem {
  const _SceneItem(this.bounds, this.faces);

  final List<double> bounds;
  final List<_SceneFace> faces;
}

class _SceneFace {
  const _SceneFace(this.points, this.ink);

  final List<Offset> points;
  final String ink;
}

class _IntroductionScenePainter extends CustomPainter {
  const _IntroductionScenePainter({
    required this.geometry,
    required this.category,
    required this.unit,
    required this.earned,
    required this.dark,
  });

  final _BuiltIntroductionScene geometry;
  final String category;
  final double unit;
  final bool earned;
  final bool dark;

  @override
  void paint(Canvas canvas, Size size) {
    final palette = KubusBadgePalette.of(
      category,
      dark: dark,
      earned: earned,
    );
    final paths = <Path>[
      for (final face in geometry.faces)
        Path()
          ..addPolygon(
            <Offset>[for (final point in face.points) point * unit],
            true,
          ),
    ];
    canvas
      ..save()
      ..translate(
        _pad - geometry.bounds.left * unit,
        _pad - geometry.bounds.top * unit,
      );
    final shadow = earned ? math.max(3.0, unit * 0.2).toDouble() : 0.0;
    if (shadow > 0) {
      canvas
        ..save()
        ..translate(shadow, shadow);
      for (final path in paths) {
        canvas.drawPath(path, Paint()..color = palette.shadow);
      }
      canvas.restore();
    }
    final outline = Paint()
      ..style = PaintingStyle.stroke
      ..strokeJoin = StrokeJoin.round
      ..strokeWidth = 2
      ..color = palette.line;
    for (final path in paths) {
      canvas.drawPath(path, outline);
    }
    for (var index = 0; index < paths.length; index++) {
      final path = paths[index];
      final fill = palette.fill(geometry.faces[index].ink);
      canvas.drawPath(path, Paint()..color = fill);
      canvas.drawPath(
        path,
        outline
          ..strokeWidth = earned ? 0.5 : 0.7
          ..color = earned ? fill : palette.line,
      );
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(_IntroductionScenePainter old) =>
      old.geometry != geometry ||
      old.category != category ||
      old.unit != unit ||
      old.earned != earned ||
      old.dark != dark;
}
