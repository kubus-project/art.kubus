import 'package:flutter/material.dart';

import '../../utils/kubus_family_tokens.dart';
import '../common/kubus_icon.dart';
import '../home/home_parts.dart' show HomeLink;

/// Something this account should do: what it is, why, and one link that does
/// it. It is part of the page, not a card laid on it.
class ProfileAccountNotice extends StatelessWidget {
  const ProfileAccountNotice({
    super.key,
    required this.glyph,
    required this.title,
    required this.text,
    required this.action,
    required this.onAction,
    this.dismissLabel,
    this.onDismiss,
  });

  final KubusGlyph glyph;
  final String title;
  final String text;
  final String action;
  final VoidCallback onAction;

  /// Only a suggestion can be put off.
  final String? dismissLabel;
  final VoidCallback? onDismiss;

  @override
  Widget build(BuildContext context) {
    final type = KubusFamilyType.of(context);
    final colors = KubusFamilyColors.of(context);
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        KubusIcon(glyph, size: 20, color: colors.ink),
        const SizedBox(width: KubusSpace.s13),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(title, style: type.rowTitle),
              const SizedBox(height: KubusSpace.s8),
              Text(text, style: type.small),
              Wrap(
                spacing: KubusSpace.s21,
                children: [
                  HomeLink(action, onAction, start: true),
                  if (dismissLabel != null && onDismiss != null)
                    HomeLink(dismissLabel!, onDismiss!, start: true),
                ],
              ),
            ],
          ),
        ),
      ],
    );
  }
}
