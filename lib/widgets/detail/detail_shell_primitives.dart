import 'package:flutter/material.dart';

import '../../utils/kubus_family_tokens.dart';

class DetailContextItem {
  const DetailContextItem({
    required this.value,
    this.label,
  });

  final String value;
  final String? label;
}

class DetailContextCluster extends StatelessWidget {
  const DetailContextCluster({
    super.key,
    required this.items,
  });

  final List<DetailContextItem> items;

  @override
  Widget build(BuildContext context) {
    final family = KubusFamilyColors.of(context);
    final type = KubusFamilyType.of(context);
    final visible = items
        .where((item) => item.value.trim().isNotEmpty)
        .toList(growable: false);
    if (visible.isEmpty) return const SizedBox.shrink();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (var index = 0; index < visible.length; index++) ...[
          if (index > 0) const SizedBox(height: KubusSpace.s8),
          Text.rich(
            TextSpan(
              children: [
                TextSpan(
                  text: visible[index].value,
                  style: type.smallStrong.copyWith(
                    color: family.ink,
                  ),
                ),
                if ((visible[index].label ?? '').trim().isNotEmpty)
                  TextSpan(
                    text: ' ${visible[index].label}',
                    style: type.small.copyWith(color: family.secondary),
                  ),
              ],
            ),
            style: type.small,
          ),
        ],
      ],
    );
  }
}
