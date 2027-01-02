import '../../models/promotion.dart';
import '../../utils/media_url_resolver.dart';

/// Which rail entities are previewed as an identity rather than as a cultural
/// object.
///
/// An artist rail and an institution rail are both rails of *who*, so they get
/// the same identity-led composition. Giving the dedicated composition to
/// profiles alone left institutions reading as anonymous media cards.
bool homeRailItemIsIdentity(PromotionEntityType entityType) =>
    entityType == PromotionEntityType.profile ||
    entityType == PromotionEntityType.institution;

/// Only explicit cover fields belong behind the portrait.
String? resolveHomeRailIdentityCover(HomeRailItem item) {
  for (final key in const <String>[
    'coverImage',
    'coverImageUrl',
    'cover_image_url',
    'cover_image',
    'coverUrl',
    'cover_url',
    'banner',
    'bannerUrl',
    'banner_url',
  ]) {
    final raw = item.raw[key]?.toString().trim();
    if (raw == null || raw.isEmpty) continue;
    final resolved = MediaUrlResolver.resolveDisplayUrl(raw);
    if (resolved != null && resolved.isNotEmpty) {
      return resolved;
    }
  }
  return null;
}
