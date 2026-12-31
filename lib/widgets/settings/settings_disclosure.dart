import 'package:flutter/material.dart';

import '../../utils/kubus_family_tokens.dart';
import '../common/kubus_family_brand.dart';
import '../common/kubus_icon.dart';

/// A Settings row that opens in place: icon, name, what it holds now, chevron.
/// What belongs to the row stands under its name, not under its icon.
class SettingsDisclosure extends StatelessWidget {
  const SettingsDisclosure({
    super.key,
    required this.glyph,
    required this.title,
    required this.open,
    required this.onTap,
    required this.children,
    this.value,
  });

  final KubusGlyph glyph;
  final String title;

  /// Stands at the row's end, or under the name where there is no room.
  final String? value;
  final bool open;
  final VoidCallback onTap;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    final type = KubusFamilyType.of(context);
    final value = this.value;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Semantics(
          button: true,
          expanded: open,
          child: InkWell(
            onTap: onTap,
            child: ConstrainedBox(
              constraints: const BoxConstraints(minHeight: 48),
              child: Row(
                children: [
                  KubusIcon(glyph, size: 20),
                  const SizedBox(width: 13),
                  Expanded(
                    child: LayoutBuilder(builder: (context, box) {
                      final stacked = box.maxWidth < 230 ||
                          MediaQuery.textScalerOf(context).scale(17) > 21;
                      final name = KubusFamilyBrandText(
                        title,
                        style: type.body.copyWith(fontWeight: FontWeight.w600),
                      );
                      if (stacked) {
                        return Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            name,
                            if (value != null) Text(value, style: type.small),
                          ],
                        );
                      }
                      return Row(children: [
                        Expanded(child: name),
                        if (value != null) Text(value, style: type.small),
                      ]);
                    }),
                  ),
                  const SizedBox(width: 13),
                  KubusIcon(KubusGlyph.chevron,
                      size: 16,
                      quarterTurns: open ? 0 : 3,
                      color: KubusFamilyColors.of(context).secondary),
                ],
              ),
            ),
          ),
        ),
        if (open)
          Padding(
            padding: const EdgeInsets.only(left: 33),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: children,
            ),
          ),
      ],
    );
  }
}

/// One thing in an opened row: its name, a quiet line, and the one action that
/// ends it. The action goes under the words where there is no room beside them.
class SettingsDisclosureItem extends StatelessWidget {
  const SettingsDisclosureItem({
    super.key,
    required this.name,
    required this.action,
    this.detail,
  });

  final String name;
  final String? detail;
  final Widget action;

  @override
  Widget build(BuildContext context) {
    final type = KubusFamilyType.of(context);
    final detail = this.detail;
    final words = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(name, style: type.body),
        if (detail != null) Text(detail, style: type.small),
      ],
    );
    return ConstrainedBox(
      constraints: const BoxConstraints(minHeight: 48),
      child: LayoutBuilder(builder: (context, box) {
        final stacked = box.maxWidth < 380 ||
            MediaQuery.textScalerOf(context).scale(17) > 21;
        return stacked
            ? Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [words, action],
              )
            : Row(children: [Expanded(child: words), action]);
      }),
    );
  }
}
