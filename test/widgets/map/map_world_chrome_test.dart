import 'dart:io';

import 'package:art_kubus/widgets/map/map_cluster_stack.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('a larger group stands taller', () {
    expect(
        MapClusterStack.height(340), greaterThan(MapClusterStack.height(48)));
  });
  // R59/7 and R59/12: no group card without a press, and the unused world
  // tools are gone.
  test('the world view carries no card or tools of its own', () {
    final source =
        File('lib/widgets/map/map_world_chrome.dart').readAsStringSync();
    for (final part in [
      'worldFocus',
      'MapWorldTools',
      'mapWorldShortcut',
      'showWorldActions',
      'MapWorldCard',
    ]) {
      expect(source, isNot(contains(part)), reason: part);
    }
  });
  // R49: the sentence about reduced motion was an annotation of the drawing.
  test('the world view says nothing about its own motion', () {
    for (final path in [
      'lib/widgets/map/map_world_chrome.dart',
      'lib/screens/map_screen.dart',
      'lib/screens/desktop/desktop_map_screen.dart',
      'lib/screens/map_core/map_screen_base.dart',
      'lib/screens/map_core/map_screen_reads.dart',
      'lib/screens/map_core/map_screen_targets.dart',
      'lib/screens/map_core/map_screen_tutorial.dart',
      'lib/l10n/app_en.arb',
      'lib/l10n/app_sl.arb',
    ]) {
      final source = File(path).readAsStringSync();
      expect(source, isNot(contains('mapGlobeReducedMotion')), reason: path);
      expect(source, isNot(contains('showNote')), reason: path);
    }
  });
}
