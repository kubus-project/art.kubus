import 'dart:io';

import 'package:art_kubus/l10n/app_localizations_en.dart';
import 'package:art_kubus/l10n/app_localizations_sl.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('map plurals follow English and Slovene cardinal rules', () {
    final en = AppLocalizationsEn();
    final sl = AppLocalizationsSl();
    expect(en.mapGlobeRecords(1), '1 record');
    expect(en.mapGlobeRecords(340), '340 records');
    for (final n in [0, 1, 2, 3, 4, 5, 11, 12, 21, 101, 102, 103, 104, 111]) {
      final records = switch (n % 100) {
        1 => 'zapis',
        2 => 'zapisa',
        3 || 4 => 'zapisi',
        _ => 'zapisov'
      };
      expect(sl.mapGlobeRecords(n), '$n $records');
      final (place, kind, result) = switch (n % 100) {
        1 => ('kraj', 'Skrita vrsta', 'rezultat'),
        2 => ('kraja', 'Skriti vrsti', 'rezultata'),
        3 || 4 => ('kraje', 'Skrite vrste', 'rezultati'),
        _ => ('krajev', 'Skritih vrst', 'rezultatov'),
      };
      expect(sl.mapFilterShowPlaces(n), 'Prikaži $n $place');
      expect(sl.mapFilterHiddenKinds(n), '$kind: $n');
      expect(sl.mapSearchResultSummary(n),
          '$n $result · Za iskanje vnesi vsaj 2 znaka');
      expect(sl.mapCardNearbyCount(n), '$n v bližini');
      expect(en.mapFilterShowPlaces(n),
          n == 1 ? 'Show 1 place' : 'Show $n places');
      expect(en.mapFilterHiddenKinds(n),
          n == 1 ? '1 kind hidden' : '$n kinds hidden');
      expect(en.mapSearchResultSummary(n),
          '$n ${n == 1 ? "result" : "results"} · type at least 2 characters');
      expect(en.mapCardNearbyCount(n), '$n nearby');
    }
  });

  test('map copy stays in ARB, including compact and accessible labels', () {
    // Locale-dependent dimensions are valid. User-visible literals behind
    // locale checks and the former mapSl helper are not.
    final inline = RegExp(
      r'''\bmapSl\s*\('''
      r'''|\b(?:sl|isSl|isSlovene|isSlovenian)\s*(?:\?|\)\s*\{?\s*return)\s*(?:const\s*)?[\[(]*\s*['"]'''
      r'''|(?:languageCode|localeName)\s*(?:==\s*['"]sl['"]|\.startsWith\(['"]sl['"]\))'''
      r'''\s*(?:\?|\)\s*\{?\s*return)\s*['"](?!sl['"])'''
      r'''|(?:\bText\s*\(|\b(?:title|label|hintText|tooltip|semanticsLabel)\s*:)\s*['"][A-Za-zČŠŽčšž]+(?:\s+[\wČŠŽčšž]+)*['"]'''
      r'''|['"][^'"\n]*(?:[ČŠŽčšž]| KUB8\b)[^'"\n]*['"]''',
    );
    final violations = <String>[];
    for (final path in const [
      'lib/features/map/shared/map_marker_overlay_actions.dart',
      'lib/features/map/shared/map_screen_shared_helpers.dart',
      'lib/features/map/shared/marker_overlay_card_metrics.dart',
      'lib/screens/desktop/desktop_map_screen.dart',
      'lib/screens/map_screen.dart',
      'lib/widgets/common/kubus_marker_overlay_card.dart',
      'lib/widgets/common/kubus_marker_overlay_card_body.dart',
      'lib/widgets/common/kubus_marker_overlay_card_footer.dart',
      'lib/widgets/common/kubus_marker_overlay_card_header.dart',
      'lib/widgets/common/kubus_marker_overlay_card_media.dart',
      'lib/widgets/common/kubus_marker_overlay_card_support.dart',
      'lib/widgets/map/controls/kubus_map_primary_controls.dart',
      'lib/widgets/map/filters/kubus_map_constraint_strip.dart',
      'lib/widgets/map/filters/kubus_map_filter_content.dart',
      'lib/widgets/map/filters/kubus_map_marker_layer_chips.dart',
      'lib/widgets/map/map_desktop_chrome.dart',
      'lib/widgets/map/map_family_chrome.dart',
      'lib/widgets/map/map_world_chrome.dart',
      'lib/widgets/map/panels/marker_composer.dart',
      'lib/widgets/map/panels/marker_composer_controls.dart',
      'lib/widgets/map/panels/kubus_marker_form_content.dart',
      'lib/widgets/map/panels/kubus_marker_form_content_parts.dart',
      'lib/screens/map_markers/marker_editor_view.dart',
      'lib/widgets/map_marker_dialog.dart',
      'lib/widgets/map/map_request_failure.dart',
      'lib/widgets/map/map_result_rows.dart',
      'lib/widgets/map/navigation/kubus_walking_navigation_panel.dart',
      'lib/widgets/map/navigation/map_route_sheet.dart',
      'lib/widgets/map/nearby/kubus_nearby_art_panel.dart',
      'lib/widgets/map/nearby/kubus_nearby_art_panel_body.dart',
      'lib/widgets/map/nearby/kubus_nearby_art_panel_header.dart',
      'lib/widgets/map/nearby/kubus_nearby_art_panel_items.dart',
      'lib/widgets/map/nearby/kubus_nearby_art_panel_states.dart',
      'lib/widgets/map/nearby/kubus_nearby_art_panel_types.dart',
      'lib/widgets/search/kubus_search_controller.dart',
    ]) {
      final code = File(path)
          .readAsStringSync()
          .replaceAll(RegExp(r'^\s*//.*$', multiLine: true), '');
      for (final match in inline.allMatches(code)) {
        violations.add('$path: ${match[0]}');
      }
    }
    expect(violations, isEmpty);
  });
}
