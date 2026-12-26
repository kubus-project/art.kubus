import 'package:flutter/material.dart';

import '../../utils/kubus_family_tokens.dart';
import '../home/home_parts.dart' show HomeLink;

/// The heading of a plain section on a profile page. Its link always stands
/// at the right end of the heading's own line; where the two do not fit
/// beside each other (large text), the link goes under the words, on the left
/// edge everything else on the page starts from.
class ProfileSectionHeading extends StatelessWidget {
  const ProfileSectionHeading(
    this.title, {
    super.key,
    this.subtitle,
    this.action,
    this.onAction,
  });

  final String title;
  final String? subtitle;
  final String? action;
  final VoidCallback? onAction;

  double _width(BuildContext context, String text, TextStyle style) {
    final painter = TextPainter(
      text: TextSpan(text: text, style: style),
      textDirection: Directionality.of(context),
      textScaler: MediaQuery.textScalerOf(context),
      maxLines: 1,
    )..layout();
    final width = painter.width;
    painter.dispose();
    return width;
  }

  @override
  Widget build(BuildContext context) {
    final type = KubusFamilyType.of(context);
    final heading = Semantics(
      header: true,
      child: Text(title, style: type.section),
    );
    final label = action;
    final press = onAction;
    final line = label == null || press == null
        ? heading
        : LayoutBuilder(
            builder: (context, constraints) {
              final link = _width(context, label, type.link);
              final fits = _width(context, title, type.section) +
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
    final under = subtitle;
    if (under == null || under.isEmpty) return line;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        line,
        const SizedBox(height: KubusSpace.s8),
        Text(under, style: type.small),
      ],
    );
  }
}
