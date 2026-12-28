import 'package:flutter/material.dart';

import 'kubus_mark_data.dart';

/// The a.k mark standing still, as the native and web launch screens draw it,
/// so nothing moves when Flutter takes over. It shrinks into a lower place.
class KubusBootMark extends StatelessWidget {
  const KubusBootMark({super.key});

  /// The height of the mark on every launch screen.
  static const double height = 96;

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    return Semantics(
      label: 'art.kubus',
      image: true,
      child: FittedBox(
        fit: BoxFit.scaleDown,
        child: SizedBox(
          width: height * kubusMarkSize.width / kubusMarkSize.height,
          height: height,
          child: CustomPaint(
            painter: _MarkPainter(
              dark ? kubusMarkColoursDark : kubusMarkColoursLight,
            ),
          ),
        ),
      ),
    );
  }
}

class _MarkPainter extends CustomPainter {
  const _MarkPainter(this.colours);

  /// Ink, art, kubus.
  final List<Color> colours;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.scale(size.height / kubusMarkSize.height);
    const squares = [kubusMarkInk, kubusMarkArt, kubusMarkKubus];
    for (var i = 0; i < squares.length; i++) {
      final path = Path();
      for (final loop in squares[i]) {
        path.addPolygon(loop, true);
      }
      canvas.drawPath(path, Paint()..color = colours[i]);
    }
  }

  @override
  bool shouldRepaint(_MarkPainter oldDelegate) =>
      oldDelegate.colours != colours;
}
