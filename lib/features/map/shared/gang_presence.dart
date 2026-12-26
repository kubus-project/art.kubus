import 'dart:convert';

import 'package:flutter/foundation.dart';

import '../../../l10n/app_localizations.dart';
import '../../../models/institution.dart';

enum GangAnimal { billy, rolli }

enum GangVenueFact {
  noHours,
  freeEntry,
  paidEntry,
  mixedAdmission,
  closed,
  hasLift,
  open,
  openOnMonday,
  lastEntrySoon,
  justOpened,
}

/// The animals really drawn on the map right now, and on which venue. The
/// symbol layer and the tip both answer from this one value.
@immutable
class GangPresence {
  const GangPresence({
    required this.markerId,
    required this.venueId,
    required this.animals,
    this.modelKey = '',
  });

  final String markerId;
  final String modelKey;
  final String venueId;
  final List<GangAnimal> animals;

  @override
  bool operator ==(Object other) =>
      other is GangPresence &&
      other.markerId == markerId &&
      other.venueId == venueId &&
      listEquals(other.animals, animals);

  @override
  int get hashCode => Object.hash(markerId, venueId, Object.hashAll(animals));
}

class GangTipContent {
  const GangTipContent({required this.text, required this.hasJoke});

  final String text;
  final bool hasJoke;
}

/// Venues that never carry an animal, with the reason for each. Checked by
/// hand over all 235 active venues on 25 December 2026. Later memorials and
/// places of worship are caught by [gangVenueNameIsGrave].
const Map<String, String> gangExcludedVenueReasons = <String, String>{
  'b73d2aa9-2e76-4109-ad1f-5c0985c48bcd':
      'Museum Kunst der Verlorenen Generation: artists persecuted by the Nazis',
  '2489cfb6-5f50-4490-bbcd-320760adb8db':
      'Museum Gugging: former psychiatric hospital, patients were killed there',
  '78b11c54-8e66-4a4e-866b-321a7ebb32fb':
      'Museattivo Claudio Costa: former psychiatric hospital',
  'ee2464b4-8901-4049-abc3-2e47160576b6': 'Mattatoio: former slaughterhouse',
  '7dc398f9-047d-4d88-b7a0-0261c1705498':
      'Memorijalna zbirka Joze Kljakovića: memorial collection',
  'e6803a8b-51f7-4691-b201-fb857885fa27':
      'Holló László Emlékmúzeum: memorial museum',
};

/// A name that speaks of death, war, persecution or worship, in the languages
/// of the venues on the map. A miss costs a joke in the wrong place and a
/// false hit only an empty step, so the words are chosen wide.
final RegExp _graveVenueName = RegExp(
  r'(memori[ja]|emlék|gedenk|spomin|holo[ck]a|holokavst|shoah|genoci|'
  r'risiera|rižarn|taboris|taboriš|logor|lager\b|concentration|konzentration|'
  r'cemeter|friedhof|cimiter|cimeti|pokopal|groblj|temető|ossuar|kostni|'
  r'mausole|crematori|krematori|martyr|márt[ií]r|victim|vittime|\bopfer|(?<!\p{L})žrt[rv]|'
  r'deport|prison|prigion|gefängn|zapor|zatvor|börtön|psychiatr|psihiatr|'
  r'resisten|résistance|widerstand|occupation|okupac|partizan|partisan|'
  r'\bwar\b|\bguerra|\bkrieg|vojn|vojsk|ratni|hábor|militär|militar|terror|'
  r'church|chiesa|\bkirche|cerkev|crkv|templom|cathedral|cattedral|kathedral|'
  r'katedral|\bduomo\b|\bdom zu|basilica|bazilik|chapel|cappella|kapel|'
  r'abbey|abbazia|\babtei|opatij|samostan|\bstift\b|kloster|convento|convent\b|'
  r'monaster|mosque|moschee|moschea|džamij|synagog|sinagog|zsinag|'
  r'jewish|jüdisch|judovsk|židov|ebraic|sacr[ao]\b|diocesan|diözesan|škofij)',
  caseSensitive: false,
  unicode: true,
);

bool gangVenueNameIsGrave(String name) => _graveVenueName.hasMatch(name);

/// The exported sitting drawings, one image pixel per cell, and the cell under
/// each animal's feet (`ax`, `ay` of the approved cast).
const int gangSpriteWidthCells = 43;
const int gangSpriteHeightCells = 41;
(int, int) gangSpriteFootCell(GangAnimal animal) => switch (animal) {
      GangAnimal.billy => (26, 39),
      GangAnimal.rolli => (17, 39),
    };

/// Device pixels of one animal cell beside a marker of [markerWidthPx]: whole
/// wherever a whole pixel is near the approved size. Far below one pixel (a
/// one-to-one screen at the nearer zooms) rounding up would make the animal
/// half again too big, so the fraction is kept there.
double gangCellDevicePx(double markerWidthPx, double devicePixelRatio) {
  final raw = markerWidthPx *
      gangSpriteScaleAtReferenceWidth /
      gangReferenceMarkerWidthPx *
      devicePixelRatio;
  return raw >= 0.75 ? raw.roundToDouble() : raw;
}

(int, int) gangSpriteDeviceSize(double cell) => (
      (gangSpriteWidthCells * cell).round(),
      (gangSpriteHeightCells * cell).round(),
    );

/// `icon-offset` for a bottom-centre anchored image drawn at device size, so
/// that the foot cell lands on [step] and the image edges on whole pixels.
List<double> gangIconOffset({
  required GangAnimal animal,
  required (double, double) step,
  required double markerWidthPx,
  required double devicePixelRatio,
}) {
  final cell = gangCellDevicePx(markerWidthPx, devicePixelRatio);
  final (width, height) = gangSpriteDeviceSize(cell);
  final (footX, footY) = gangSpriteFootCell(animal);
  // Step position in cells of the approved drawing, then in device pixels.
  final perCell = markerWidthPx *
      gangSpriteScaleAtReferenceWidth /
      gangReferenceMarkerWidthPx *
      devicePixelRatio;
  final x = gangStepOffsetInIconUnits(step.$1) * perCell;
  final y = gangStepOffsetInIconUnits(step.$2) * perCell;
  return <double>[
    (x - footX * cell).round() + width / 2,
    ((y - footY * cell).round() + height).toDouble(),
  ];
}

/// How much of the marker's square a building drawing fills from its foot up.
/// The tip stands on the drawing, not on the empty top of the square.
const double gangBuildingDrawnHeight = 0.79;

/// Narrower than this the animals are faded out, and their tip with them.
const double gangFadeStartWidthPx = 60;

const double gangReferenceMarkerWidthPx = 95;
const double gangSpriteScaleAtReferenceWidth = 0.24;
const double gangStepOffsetIconUnitsPerMarkerWidth =
    gangReferenceMarkerWidthPx / gangSpriteScaleAtReferenceWidth;

/// MapLibre multiplies `icon-offset` by `icon-size`. The approved step values
/// are in marker widths, so convert them back to sprite-space units here.
double gangStepOffsetInIconUnits(double markerWidthFraction) =>
    markerWidthFraction * gangStepOffsetIconUnitsPerMarkerWidth;

const List<List<GangAnimal>> _gangShareSlots = <List<GangAnimal>>[
  <GangAnimal>[GangAnimal.billy],
  <GangAnimal>[GangAnimal.billy],
  <GangAnimal>[GangAnimal.billy],
  <GangAnimal>[GangAnimal.billy],
  <GangAnimal>[GangAnimal.billy],
  <GangAnimal>[GangAnimal.billy],
  <GangAnimal>[GangAnimal.billy],
  <GangAnimal>[GangAnimal.rolli],
  <GangAnimal>[GangAnimal.rolli],
  <GangAnimal>[GangAnimal.rolli],
  <GangAnimal>[GangAnimal.rolli],
  <GangAnimal>[GangAnimal.rolli],
  <GangAnimal>[GangAnimal.rolli],
  <GangAnimal>[GangAnimal.billy, GangAnimal.rolli],
  <GangAnimal>[GangAnimal.billy, GangAnimal.rolli],
  <GangAnimal>[GangAnimal.billy, GangAnimal.rolli],
  <GangAnimal>[],
  <GangAnimal>[],
  <GangAnimal>[],
  <GangAnimal>[],
];

List<GangAnimal> gangAnimalsForShareSlot(int slot) {
  if (slot < 0 || slot >= _gangShareSlots.length) {
    throw RangeError.range(slot, 0, _gangShareSlots.length - 1, 'slot');
  }
  return _gangShareSlots[slot];
}

int gangShareSlotForVenue(String venueId, DateTime localDay) {
  final day = '${localDay.year.toString().padLeft(4, '0')}-'
      '${localDay.month.toString().padLeft(2, '0')}-'
      '${localDay.day.toString().padLeft(2, '0')}';
  final input = utf8.encode('$venueId|$day');
  var hash = 0x811c9dc5;
  for (final byte in input) {
    hash ^= byte;
    // In two halves: a browser's numbers cannot hold the whole product, and
    // every platform must give the same animal at a venue on a day.
    hash = ((hash & 0xffff) * 0x01000193 +
            ((((hash >> 16) * 0x01000193) & 0xffff) << 16)) &
        0xffffffff;
  }
  return hash % _gangShareSlots.length;
}

bool gangVenueKindMayCarry(String recordedKind) {
  final rawKind = recordedKind.trim();
  final kind = (rawKind == 'artsCentre' ? 'arts_centre' : rawKind)
      .toLowerCase()
      .replaceAll('-', '_')
      .replaceAll(' ', '_');
  return kind == 'museum' || kind == 'gallery' || kind == 'arts_centre';
}

List<GangAnimal> gangAnimalsForVenue({
  required String venueId,
  required String venueName,
  required DateTime localDay,
  required String recordedKind,
  required String markerModelKey,
  String markerType = 'institution',
  bool showGang = true,
  bool hasPhotoCover = false,
  bool reduceMotion = false,
}) {
  final id = venueId.trim();
  if (!showGang || id.isEmpty || markerType != 'institution' || hasPhotoCover) {
    return const <GangAnimal>[];
  }
  if (!gangVenueKindMayCarry(recordedKind) ||
      gangExcludedVenueReasons.containsKey(id) ||
      gangVenueNameIsGrave(venueName) ||
      gangStepOffsetsForModel(markerModelKey) == null) {
    return const <GangAnimal>[];
  }

  // The layer uses stills in both motion modes. Reduced motion never changes
  // the deterministic venue/day result.
  return gangAnimalsForShareSlot(gangShareSlotForVenue(id, localDay));
}

/// Feet from the model point, in marker widths. Only these two models have a
/// reviewed step position; every unreviewed model returns null.
List<(double, double)>? gangStepOffsetsForModel(String markerModelKey) {
  return switch (markerModelKey) {
    'museum-1' => const <(double, double)>[(-0.215, -0.185), (-0.06, -0.095)],
    'gallery-1' => const <(double, double)>[(-0.02, -0.235)],
    _ => null,
  };
}

String gangSpriteImageId(GangAnimal animal) => 'kubus_gang_${animal.name}_sit';

String gangSpriteAssetPath(GangAnimal animal) =>
    'assets/gang/${animal.name}-sit.png';

Map<String, dynamic> gangPresenceFeatureCollection({
  required String venueId,
  required double longitude,
  required double latitude,
  required String markerModelKey,
  required List<GangAnimal> animals,
  required double pitchScale,
  double markerWidthPx = gangReferenceMarkerWidthPx,
  double devicePixelRatio = 1,
}) {
  final steps = gangStepOffsetsForModel(markerModelKey);
  final features = <Map<String, dynamic>>[];
  if (steps != null && animals.length <= steps.length) {
    for (var index = 0;
        index < animals.length && index < steps.length;
        index++) {
      final animal = animals[index];
      final cell = gangCellDevicePx(markerWidthPx, devicePixelRatio);
      final (width, height) = gangSpriteDeviceSize(cell);
      features.add(<String, dynamic>{
        'type': 'Feature',
        'id': '$venueId:${animal.name}',
        'geometry': <String, dynamic>{
          'type': 'Point',
          'coordinates': <double>[longitude, latitude],
        },
        'properties': <String, dynamic>{
          'icon': '${gangSpriteImageId(animal)}_${width}x$height',
          'gangOffset': gangIconOffset(
            animal: animal,
            step: steps[index],
            markerWidthPx: markerWidthPx,
            devicePixelRatio: devicePixelRatio,
          ),
          // Times the marker width at a zoom stop, this is one image pixel per
          // device pixel at the resting zoom.
          'gangSizePerPx': pitchScale / (markerWidthPx * devicePixelRatio),
          'gangPitchScale': pitchScale,
        },
      });
    }
  }
  return <String, dynamic>{
    'type': 'FeatureCollection',
    'features': features,
  };
}

GangVenueFact? gangFactFromVisitorAccess({
  required String? admission,
  required String? openingHoursText,
}) {
  switch (admission?.trim().toLowerCase()) {
    case 'free':
      return GangVenueFact.freeEntry;
    case 'paid':
      return GangVenueFact.paidEntry;
    case 'mixed':
      return GangVenueFact.mixedAdmission;
  }
  if (openingHoursText == null || openingHoursText.trim().isEmpty) {
    return GangVenueFact.noHours;
  }
  // Free-form opening-hours text cannot establish open, closed, or a time.
  return null;
}

/// The recorded fact of a venue whose record has been read. A record without
/// visitor information is a venue with no hours on record.
GangVenueFact? gangVenueFactForInstitution(Institution? institution) {
  if (institution == null) return null;
  final access = institution.visitorAccess;
  if (access == null) return GangVenueFact.noHours;
  return gangFactFromVisitorAccess(
    admission: access.admission?.name ?? access.admissionText,
    openingHoursText: access.openingHoursText,
  );
}

String gangPlainFactForInstitution({
  required Institution? institution,
  required String admissionLabel,
  required String freeLabel,
  required String paidLabel,
  required String mixedLabel,
  required String openingHoursLabel,
}) {
  final access = institution?.visitorAccess;
  return gangPlainFactForVisitorAccess(
    admission: access?.admission?.name ?? access?.admissionText,
    openingHoursText: access?.openingHoursText,
    admissionLabel: admissionLabel,
    freeLabel: freeLabel,
    paidLabel: paidLabel,
    mixedLabel: mixedLabel,
    openingHoursLabel: openingHoursLabel,
  );
}

String gangPlainFactForVisitorAccess({
  required String? admission,
  required String? openingHoursText,
  required String admissionLabel,
  required String freeLabel,
  required String paidLabel,
  required String mixedLabel,
  required String openingHoursLabel,
}) {
  // An unknown is left out: with nothing recorded there is no line at all.
  switch (admission?.trim().toLowerCase()) {
    case 'free':
      return freeLabel;
    case 'paid':
      return '$admissionLabel: $paidLabel';
    case 'mixed':
      // With the label in front it does not fit the card's one line.
      return mixedLabel;
  }
  final text = admission?.trim() ?? '';
  if (text.isNotEmpty && text.toLowerCase() != 'unknown') {
    return '$admissionLabel: $text';
  }
  final hours = openingHoursText?.trim() ?? '';
  return hours.isEmpty ? '' : '$openingHoursLabel: $hours';
}

/// The approved line for the fact, or the plain fact where the reader's
/// language has no read line yet. No approved line means no tip.
GangTipContent? gangTipContentFor({
  required List<GangAnimal> animals,
  required GangVenueFact fact,
  required String plainFact,
  required AppLocalizations l10n,
  bool showGang = true,
}) {
  if (!showGang || animals.isEmpty) return null;
  final line = _approvedGangLine(animals, fact, l10n);
  if (line == null) return null;
  if (line.trim().isNotEmpty) {
    return GangTipContent(text: line, hasJoke: true);
  }
  final trimmedFact = plainFact.trim();
  return trimmedFact.isEmpty
      ? null
      : GangTipContent(text: trimmedFact, hasJoke: false);
}

String? _approvedGangLine(
  List<GangAnimal> animals,
  GangVenueFact fact,
  AppLocalizations l10n,
) {
  if (animals.length > 1) {
    return switch (fact) {
      GangVenueFact.lastEntrySoon => l10n.gangTipBothLastEntrySoon,
      GangVenueFact.justOpened => l10n.gangTipBothJustOpened,
      _ => null,
    };
  }

  final first = animals.single;
  final second =
      first == GangAnimal.billy ? GangAnimal.rolli : GangAnimal.billy;
  return _lineFor(first, fact, l10n) ?? _lineFor(second, fact, l10n);
}

String? _lineFor(
  GangAnimal animal,
  GangVenueFact fact,
  AppLocalizations l10n,
) {
  return switch ((animal, fact)) {
    (GangAnimal.billy, GangVenueFact.closed) => l10n.gangTipBillyClosedMonday,
    (GangAnimal.billy, GangVenueFact.hasLift) => l10n.gangTipBillyHasLift,
    (GangAnimal.billy, GangVenueFact.open) => l10n.gangTipBillyOpen,
    (GangAnimal.billy, GangVenueFact.noHours) => l10n.gangTipBillyNoHours,
    (GangAnimal.rolli, GangVenueFact.openOnMonday) =>
      l10n.gangTipRolliOpenMonday,
    (GangAnimal.rolli, GangVenueFact.closed) => l10n.gangTipRolliClosed,
    (GangAnimal.rolli, GangVenueFact.freeEntry) => l10n.gangTipRolliFreeEntry,
    (GangAnimal.rolli, GangVenueFact.noHours) => l10n.gangTipRolliNoHours,
    _ => null,
  };
}
