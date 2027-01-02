import 'package:flutter/material.dart';

import '../../utils/kubus_family_tokens.dart';
import '../../utils/kubus_text_size.dart';
import '../home/home_parts.dart' show HomeLink;

/// The heading of a plain section on a profile page. Its link always stands
/// at the right end of the heading's own line; where the two do not fit
/// beside each other (large text), the link goes under the words, on the left
/// edge everything else on the page starts from.
class ProfileSectionHeading extends StatelessWidget {
  const ProfileSectionHeading(
    this.title, {
    super.key,
    this.action,
    this.onAction,
  });

  final String title;
  final String? action;
  final VoidCallback? onAction;

  @override
  Widget build(BuildContext context) {
    final type = KubusFamilyType.of(context);
    final heading = Semantics(
      header: true,
      child: Text(title, style: type.section),
    );
    final label = action;
    final press = onAction;
    return label == null || press == null
        ? heading
        : LayoutBuilder(
            builder: (context, constraints) {
              final link = kubusLineWidth(context, label, type.link);
              final fits = kubusLineWidth(context, title, type.section) +
                      KubusSpace.s13 +
                      (link < 44 ? 44 : link) <=
                  constraints.maxWidth;
              if (!fits) {
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [heading, HomeLink(label, press, start: true)],
                );
              }
              return Row(
                crossAxisAlignment: CrossAxisAlignment.baseline,
                textBaseline: TextBaseline.alphabetic,
                children: [Expanded(child: heading), HomeLink(label, press)],
              );
            },
          );
  }
}
