import 'package:flutter/material.dart';

import '../models/promotion.dart';
import 'kubus_color_roles.dart';

/// The kinds of thing the product previews as an entity card.
///
/// Wider than [PromotionEntityType] because a profile previews collections too,
/// and narrower than the map's marker taxonomy because a card is an editorial
/// preview, not a cartographic object.
enum KubusEntityKind {
  artwork,
  collection,
  event,
  exhibition,
  profile,
  institution,
  post,
}

/// Single source of truth for the entity accent across the product.
///
/// A Home opening, a profile portfolio card and a studio gallery card for the
/// same kind of thing must read as the same entity family, so they all resolve
/// their colour here rather than each picking their own.
///
/// Colour is only ever a *secondary* signal: the words keep each entity kind
/// identifiable without it.
class KubusEntitySemantics {
  const KubusEntitySemantics._();

  /// Restrained, theme-aware accent from the [KubusColorRoles] stat palette.
  ///
  /// Four of the six match `AppColorUtils.markerSubjectColor` so a marker on
  /// the map and its card read as the same family; `profile` takes a calm blue
  /// because artist identity red would clash with the event coral.
  static Color accentFor(KubusEntityKind kind, KubusColorRoles roles) {
    switch (kind) {
      case KubusEntityKind.artwork:
        return roles.statTeal;
      case KubusEntityKind.collection:
        return roles.statAmber;
      case KubusEntityKind.event:
        return roles.event;
      case KubusEntityKind.exhibition:
        return roles.exhibition;
      case KubusEntityKind.profile:
        return roles.statBlue;
      case KubusEntityKind.institution:
        return roles.statGreen;
      case KubusEntityKind.post:
        return roles.statBlue;
    }
  }

  static Color of(BuildContext context, KubusEntityKind kind) =>
      accentFor(kind, KubusColorRoles.of(context));

  static KubusEntityKind fromHomeOpening(HomeOpeningEntityType type) {
    switch (type) {
      case HomeOpeningEntityType.artwork:
        return KubusEntityKind.artwork;
      case HomeOpeningEntityType.profile:
        return KubusEntityKind.profile;
      case HomeOpeningEntityType.institution:
        return KubusEntityKind.institution;
      case HomeOpeningEntityType.event:
        return KubusEntityKind.event;
      case HomeOpeningEntityType.exhibition:
        return KubusEntityKind.exhibition;
      case HomeOpeningEntityType.collection:
        return KubusEntityKind.collection;
      case HomeOpeningEntityType.post:
        return KubusEntityKind.post;
    }
  }
}
