import 'package:flutter/material.dart';

import '../../utils/kubus_family_tokens.dart';
import '../common/kubus_family_brand.dart';
import '../common/kubus_flat_tap.dart';

/// One found record in the community search: a name, what is said about it and
/// what a tap does. The row is one button named by everything it shows: a
/// person's handle and marks as well as a tag's count.
class CommunitySearchRow extends StatelessWidget {
  const CommunitySearchRow({
    super.key,
    required this.title,
    required this.onTap,
    this.subtitle,
    this.leading,
    this.trailing,
  });

  final Widget title;
  final String? subtitle;
  final Widget? leading;
  final Widget? trailing;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final type = KubusFamilyType.of(context);
    final colors = KubusFamilyColors.of(context);
    final said = subtitle;
    return KubusFlatTap(
      onTap: onTap,
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: KubusSpace.s55),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: KubusSpace.s8),
          child: Row(
            children: [
              if (leading != null) ...[
                SizedBox.square(dimension: KubusSpace.s55, child: leading),
                const SizedBox(width: KubusSpace.s13),
              ],
              Expanded(
                child: said == null
                    ? title
                    : Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          title,
                          const SizedBox(height: KubusSpace.s8),
                          KubusFamilyBrandText(
                            said,
                            style: type.small.copyWith(color: colors.secondary),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ],
                      ),
              ),
              if (trailing != null) ...[
                const SizedBox(width: KubusSpace.s13),
                trailing!,
              ],
            ],
          ),
        ),
      ),
    );
  }
}
