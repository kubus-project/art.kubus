import 'dart:async';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../l10n/app_localizations.dart';
import '../../../models/art_marker.dart';
import '../../../models/institution.dart';
import '../../../providers/institution_provider.dart';
import '../../../services/settings_service.dart';
import '../../../widgets/map/gang_tip_overlay.dart';
import 'gang_presence.dart';

/// What both map screens say about a venue: the plain fact on its card, and
/// the tip over the animals the map layer has really drawn.
class MapVenueFacts {
  final Set<String> _requested = <String>{};

  /// The venue's record. The list read holds only part of the venues, so a
  /// missing one is asked for once and [onLoaded] redraws.
  Institution? _venue(
    BuildContext context,
    String venueId,
    VoidCallback onLoaded,
  ) {
    final InstitutionProvider provider;
    try {
      provider = context.read<InstitutionProvider>();
    } on ProviderNotFoundException {
      return null;
    }
    final known = provider.getInstitutionById(venueId);
    if (known == null && venueId.isNotEmpty && _requested.add(venueId)) {
      unawaited(provider.fetchInstitution(venueId).then((venue) {
        if (venue != null) onLoaded();
      }, onError: (Object _) {
        // No record, no fact. The next selection asks again.
        _requested.remove(venueId);
      }));
    }
    return known;
  }

  String _plainFact(Institution? institution, AppLocalizations l10n) =>
      gangPlainFactForInstitution(
        institution: institution,
        admissionLabel: l10n.institutionDetailAdmission,
        freeLabel: l10n.institutionDetailAdmissionFree,
        paidLabel: l10n.institutionDetailAdmissionPaid,
        mixedLabel: l10n.institutionDetailAdmissionMixed,
        openingHoursLabel: l10n.institutionDetailOpeningHours,
      );

  /// Stays with the gang switched off. Null when nothing is recorded.
  String? factText(
    BuildContext context,
    ArtMarker marker, {
    required VoidCallback onLoaded,
  }) {
    if (marker.type != ArtMarkerType.institution) return null;
    final venue = _venue(context, marker.subjectId?.trim() ?? '', onLoaded);
    if (venue == null) return null;
    final fact = _plainFact(venue, AppLocalizations.of(context)!);
    return fact.isEmpty ? null : fact;
  }

  /// The tip of the selected [marker], only while the layer draws an animal
  /// on it.
  Widget tip({
    required ValueNotifier<GangPresence?> presence,
    required ArtMarker marker,
    required int selectionToken,
    required VoidCallback onLoaded,
    required double Function() buildingHeight,
    required ValueNotifier<Offset?> anchor,
    required ValueNotifier<GangTipOverlayCardLayout?> cardLayout,
    double topClearance = 112,
    double bottomClearance = 104,
    double leftClearance = 16,
    double rightClearance = 16,
  }) {
    return ValueListenableBuilder<GangPresence?>(
      valueListenable: presence,
      builder: (context, shown, _) {
        if (shown == null || shown.markerId != marker.id) {
          return const SizedBox.shrink();
        }
        final venue = _venue(context, shown.venueId, onLoaded);
        final fact = gangVenueFactForInstitution(venue);
        if (fact == null) return const SizedBox.shrink();
        final l10n = AppLocalizations.of(context)!;
        final content = gangTipContentFor(
          animals: shown.animals,
          fact: fact,
          plainFact: _plainFact(venue, l10n),
          l10n: l10n,
        );
        if (content == null) return const SizedBox.shrink();
        return GangTipOverlay(
          key: ValueKey<String>('gang_tip:${marker.id}:$selectionToken'),
          venueId: shown.venueId,
          selectionToken: selectionToken,
          text: content.text,
          localDay: DateTime.now(),
          buildingHeightPx: buildingHeight() * gangBuildingDrawnHeight,
          liveBuildingHeight: () => buildingHeight() * gangBuildingDrawnHeight,
          anchor: anchor,
          cardLayout: cardLayout,
          showGang: SettingsService.showAnimals,
          topClearance: topClearance,
          bottomClearance: bottomClearance,
          leftClearance: leftClearance,
          rightClearance: rightClearance,
        );
      },
    );
  }
}
