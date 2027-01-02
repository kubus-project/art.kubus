import 'dart:io';

import 'package:art_kubus/l10n/app_localizations_en.dart';
import 'package:art_kubus/l10n/app_localizations_sl.dart';
import 'package:art_kubus/utils/app_color_utils.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('map plurals follow English and Slovene cardinal rules', () {
    final en = AppLocalizationsEn();
    final sl = AppLocalizationsSl();
    for (final n in [0, 1, 2, 3, 4, 5, 11, 12, 21, 101, 102, 103, 104, 111]) {
      final (place, kind, result) = switch (n % 100) {
        1 => ('kraj', 'skrita vrsta', 'rezultat'),
        2 => ('kraja', 'skriti vrsti', 'rezultata'),
        3 || 4 => ('kraje', 'skrite vrste', 'rezultati'),
        _ => ('krajev', 'skritih vrst', 'rezultatov'),
      };
      expect(sl.mapFilterShowPlaces(n), 'Prikaži $n $place');
      expect(sl.mapFilterHiddenKinds(n), '$n $kind');
      expect(sl.mapSearchResultSummary(n), '$n $result');
      expect(sl.mapCardNearbyCount(n), '$n v bližini');
      expect(en.mapFilterShowPlaces(n),
          n == 1 ? 'Show 1 place' : 'Show $n places');
      expect(en.mapFilterHiddenKinds(n),
          n == 1 ? '1 kind hidden' : '$n kinds hidden');
      expect(
          en.mapSearchResultSummary(n), '$n ${n == 1 ? "result" : "results"}');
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
      'lib/screens/map_core/map_screen_base.dart',
      'lib/screens/map_core/map_screen_reads.dart',
      'lib/screens/map_core/map_screen_targets.dart',
      'lib/screens/map_core/map_screen_tutorial.dart',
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

  test('the task names are in sentence case', () {
    final en = AppLocalizationsEn();
    expect(en.mapTaskNameBecomeArtMaster, 'Become an art master');
    expect(en.mapTaskNameWeb3Patron, 'Web3 art patron');
  });

  test('marker kind, not discovery state, selects color in both themes', () {
    for (final scheme in <ColorScheme>[
      ColorScheme.light(),
      ColorScheme.dark(),
    ]) {
      final undiscovered = AppColorUtils.markerSubjectColor(
        markerType: 'artwork',
        metadata: const <String, dynamic>{'discoveryState': 'undiscovered'},
        scheme: scheme,
      );
      final discovered = AppColorUtils.markerSubjectColor(
        markerType: 'artwork',
        metadata: const <String, dynamic>{'discoveryState': 'discovered'},
        scheme: scheme,
      );
      final institution = AppColorUtils.markerSubjectColor(
        markerType: 'institution',
        metadata: const <String, dynamic>{'discoveryState': 'discovered'},
        scheme: scheme,
      );
      expect(discovered, undiscovered);
      expect(institution, isNot(undiscovered));
    }
  });

  test('map guide explains marker shapes, colors, and filters in both locales',
      () {
    final en = AppLocalizationsEn();
    final sl = AppLocalizationsSl();

    expect(en.mapTutorialStepMarkersBody,
        'Shape and colour tell you what the marker represents.');
    expect(en.mapTutorialStepFiltersBody,
        'Filters narrow the map and list by place kind, distance, and discovery state.');
    expect(en.mapTutorialStepFiltersDesktopBody,
        'Filters narrow places by kind, distance, and discovery state.');
    expect(sl.mapTutorialStepFiltersDesktopBody, contains('po vrsti'));
    expect(sl.mapTutorialStepFiltersDesktopBody, contains('stanju odkritja'));
    expect(sl.mapTutorialStepMarkersBody,
        'Oblika in barva označevalca ti povesta, kaj je na tem mestu.');
    expect(sl.mapTutorialStepFiltersBody,
        'Filtri zožijo zemljevid in seznam po vrsti, razdalji in stanju odkritja.');
  });
}
