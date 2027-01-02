import 'dart:io';

import 'package:art_kubus/features/map/shared/map_screen_constants.dart';
import 'package:art_kubus/widgets/art_map_view.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('a page with its own credits keeps the library button off the map', () {
    // Further out than any button is wide, whatever its density.
    expect(
      ArtMapView.libraryCreditsMargins(hasOwnCredits: true)!.x,
      lessThan(-200),
    );
    expect(ArtMapView.libraryCreditsMargins(hasOwnCredits: false), isNull);
  });

  test('every map that shows its own credits says so', () {
    expect(MapScreenConstants.desktopAttributionBottomPx, 12.0);

    for (final path in [
      'lib/screens/map_screen.dart',
      'lib/screens/desktop/desktop_map_screen.dart',
      'lib/widgets/detail/place_square.dart',
    ]) {
      expect(File(path).readAsStringSync(), contains('hasOwnCredits: true'),
          reason: path);
    }
    // The phone map's own credits stand in the row with Nearby.
    expect(
      File('lib/widgets/map/map_family_chrome.dart').readAsStringSync(),
      contains('showKubusMapAttributionDialog(context)'),
    );
    // That row is gone while walking: the route's panel carries them then.
    final phone = File('lib/screens/map_screen.dart').readAsStringSync();
    final walking =
        phone.substring(phone.indexOf('Widget _buildWalkingNavigationOverlay'));
    expect(
      walking.indexOf('MapDesktopCredit('),
      inExclusiveRange(0, walking.indexOf('KubusWalkingNavigationPanel(')),
    );
  });

  test(
      'desktop suppresses native MapLibre attribution while keeping the '
      'custom button', () {
    final indexHtml =
        File('web/index.html').readAsStringSync().replaceAll('\r\n', '\n');
    // The native MapLibre attribution must be hidden on desktop so only the
    // custom attribution button is visible.
    expect(
      indexHtml,
      matches(
        RegExp(
          r'body\.kubus-desktop-map \.maplibregl-ctrl-attrib,\s*'
          r'body\.kubus-desktop-map \.maplibregl-ctrl-attrib-button \{\s*'
          r'display:\s*none\s*!important;',
        ),
      ),
    );

    final desktopSource =
        File('lib/screens/desktop/desktop_map_screen.dart').readAsStringSync();
    // The custom credits control stays on desktop: it opens the attribution dialog.
    expect(desktopSource, contains('showKubusMapAttributionDialog(context)'));

    // Mobile keeps the native attribution accessible (not display:none).
    expect(
      indexHtml,
      isNot(contains('body.kubus-mobile-map .maplibregl-ctrl-attrib {\n'
          '      display: none')),
    );
  });
}
