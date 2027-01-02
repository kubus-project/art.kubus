import 'package:flutter/material.dart';
import '../../../utils/design_tokens.dart';
import '../../../widgets/common/kubus_screen_header.dart';

/// Desktop section header.
///
/// Typographic only. A section title already names its content, so an icon
/// tile beside it would repeat the title; hierarchy comes from the type
/// scale and the spacing around the header.
class DesktopSectionHeader extends StatelessWidget {
  final String title;

  const DesktopSectionHeader({
    super.key,
    required this.title,
  });

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(
        vertical: KubusSpacing.sm + KubusSpacing.xxs,
      ),
      child: KubusHeaderText(title: title),
    );
  }
}
