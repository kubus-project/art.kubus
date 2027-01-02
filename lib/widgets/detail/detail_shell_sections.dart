import 'package:flutter/material.dart';

import '../../utils/design_tokens.dart';
import 'detail_shell_tokens.dart';

/// A standard section container with header and content.
class DetailSection extends StatelessWidget {
  final String title;
  final Widget child;

  const DetailSection({
    super.key,
    required this.title,
    required this.child,
  });

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                title,
                style: KubusTextStyles.sectionTitle.copyWith(
                  color: scheme.onSurface,
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: DetailSpacing.md),
        child,
      ],
    );
  }
}
