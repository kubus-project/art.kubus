import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';

/// Writes the window's picture to `<KUBUS_FRAMES>/<name>.png`, and does nothing
/// when that variable names no folder.
Future<void> saveFrame(WidgetTester tester, String name) async {
  final folder = Platform.environment['KUBUS_FRAMES'];
  if (folder == null || folder.isEmpty) return;
  final view = tester.binding.renderViews.first;
  final layer = view.debugLayer! as OffsetLayer;
  await tester.runAsync(() async {
    final image = await layer.toImage(view.paintBounds);
    final data = await image.toByteData(format: ui.ImageByteFormat.png);
    image.dispose();
    File('$folder/$name.png')
      ..createSync(recursive: true)
      ..writeAsBytesSync(data!.buffer.asUint8List());
  });
}
