import 'package:flutter/material.dart';

import '../../utils/avatar_media.dart';
import '../../utils/kubus_family_tokens.dart';
import '../avatar_widget.dart';
import '../common/kubus_family_brand.dart';
import '../common/kubus_cached_image.dart';
import '../common/kubus_pressable.dart';
import '../../utils/media_url_resolver.dart';
import '../common/kubus_stock_icon.dart';

/// One institution row in the community search picker, read from the migrated
/// backend shape: `institutionType` and `location` can be null, `artworkCount`
/// is null on the migrated schema, and the cover is `bannerUrl` with
/// `logoUrl` as the fallback. The row's `type` is the result kind, never a
/// label, so it is not shown.
class CommunitySearchInstitutionTile extends StatelessWidget {
  const CommunitySearchInstitutionTile({
    super.key,
    required this.institution,
    required this.fallbackName,
    required this.onTap,
  });

  final Map<String, dynamic> institution;
  final String fallbackName;
  final VoidCallback onTap;

  static String? _text(Map<String, dynamic> row, List<String> keys) {
    for (final key in keys) {
      final value = row[key];
      if (value == null) continue;
      final text = value.toString().trim();
      if (text.isNotEmpty) return text;
    }
    return null;
  }

  /// The first reference the resolver accepts, as given. An unsafe or
  /// unresolvable reference is skipped, so the next field can still show.
  static String? _firstResolvableRef(Iterable<String?> refs) {
    for (final raw in refs) {
      if (raw == null) continue;
      if (MediaUrlResolver.resolveDisplayUrl(raw) != null) return raw;
    }
    return null;
  }

  @override
  Widget build(BuildContext context) {
    final colors = KubusFamilyColors.of(context);
    final type = KubusFamilyType.of(context);
    final name = _text(institution, const ['name', 'title']) ?? fallbackName;
    final subtitle = [
      _text(institution, const ['institutionType']),
      _text(institution, const ['location', 'address']),
    ].whereType<String>().join(' - ');

    // The first safe reference wins, so an unsafe or missing banner falls
    // through to the logo. The image then walks the shared candidate chain
    // (IPFS gateways) through KubusCachedImage.
    final coverRef = _firstResolvableRef(<String?>[
      _text(institution, const ['bannerUrl']),
      _text(institution, const ['logoUrl']),
    ]);
    final id =
        _text(institution, const ['institutionId', 'institution_id', 'id']);
    final fallback = id == null
        ? KubusStockIcon(Icons.location_city, color: colors.secondary, size: 22)
        : AvatarWidget(
            wallet: '',
            subjectId: id,
            avatarUrl: AvatarMedia.managerPicture(institution),
            isInstitution: true,
            radius: KubusSpace.s21,
            cornerRadiusFactor: 0,
            fetchMissingAvatar: false,
            enableProfileNavigation: false,
            showStatusIndicator: false,
          );

    return KubusPressable(
      label: [name, if (subtitle.isNotEmpty) subtitle].join(', '),
      onPressed: onTap,
      focusGap: 0,
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: KubusSpace.s55),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: KubusSpace.s8),
          child: Row(
            children: [
              SizedBox.square(
                dimension: KubusSpace.s55,
                child: coverRef == null
                    ? Center(child: fallback)
                    : KubusCachedImage(
                        imageUrl: coverRef,
                        width: KubusSpace.s55,
                        height: KubusSpace.s55,
                        fit: BoxFit.cover,
                        placeholderBuilder: (_) => Center(child: fallback),
                        errorBuilder: (_, __, ___) => Center(child: fallback),
                      ),
              ),
              const SizedBox(width: KubusSpace.s13),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    KubusFamilyBrandText(
                      name,
                      style: type.rowTitle,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    if (subtitle.isNotEmpty) ...[
                      const SizedBox(height: KubusSpace.s8),
                      KubusFamilyBrandText(
                        subtitle,
                        style: type.smallStrong.copyWith(
                          color: colors.secondary,
                        ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ],
                  ],
                ),
              ),
              const SizedBox(width: KubusSpace.s13),
              KubusStockIcon(Icons.chevron_right,
                  size: 18, color: colors.secondary),
            ],
          ),
        ),
      ),
    );
  }
}
