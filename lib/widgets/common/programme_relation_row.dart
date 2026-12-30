import 'package:flutter/material.dart';

import '../../l10n/app_localizations.dart';
import '../../utils/kubus_entity_semantics.dart';
import '../../utils/kubus_family_tokens.dart';
import 'kubus_family_brand.dart';
import 'kubus_kind_square.dart';
import 'kubus_pressable.dart';

/// One related programme item: a picture or its day, the title, and a line
/// under the kind's square. Flat: no card, no arrow, no cut text.
class ProgrammeRelationRow extends StatelessWidget {
  const ProgrammeRelationRow({
    super.key,
    required this.leading,
    required this.title,
    required this.kind,
    required this.lines,
    required this.onOpen,
    this.spokenDate,
    this.spokenLines,
    this.showKind = false,
  });

  /// The width of the picture or day column.
  static const double leadingWidth = KubusSpace.s55;

  final Widget leading;
  final String title;
  final KubusEntityKind kind;

  /// Facts under the title; the first stands beside the kind's square.
  final List<String> lines;
  final VoidCallback onOpen;

  /// The date [leading] draws, said after the title: the drawing is not read.
  final String? spokenDate;

  /// [lines] as they are said, where [spokenDate] has said a part of them.
  final List<String>? spokenLines;

  /// Whether this row shares its list with the other programme kind.
  final bool showKind;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final kindLabel = switch (kind) {
      KubusEntityKind.exhibition => l10n.mapMarkerSubjectTypeExhibition,
      KubusEntityKind.event => l10n.mapMarkerSubjectTypeEvent,
      _ => '',
    };
    final displayLines = [
      for (var index = 0; index < lines.length; index++)
        if (showKind && index == 0 && lines[index] != kindLabel)
          '$kindLabel \u00b7 ${lines[index]}'
        else
          lines[index],
    ];
    final type = KubusFamilyType.of(context);
    final scaler = MediaQuery.textScalerOf(context);
    // A large day needs the whole width: it stands above the title.
    final stacked = scaler.scale(1) >= 1.5;
    final column = SizedBox(
      width: scaler.scale(leadingWidth),
      child: Align(alignment: AlignmentDirectional.topStart, child: leading),
    );
    final words = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        KubusFamilyBrandText(title, style: type.rowTitle),
        const SizedBox(height: KubusSpace.s8),
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: EdgeInsets.only(
                  top: KubusKindSquare.topBeside(context, type.small)),
              child: KubusKindSquare(kind: kind),
            ),
            const SizedBox(width: KubusSpace.s8),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  for (final line in displayLines)
                    Text(line, style: type.small),
                ],
              ),
            ),
          ],
        ),
      ],
    );
    return KubusPressable(
      label: [
        title,
        kindLabel,
        if (spokenDate != null) spokenDate!,
        ...(spokenLines ?? lines).where((line) => line != kindLabel),
      ].join(', '),
      onPressed: onOpen,
      child: stacked
          ? Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [column, const SizedBox(height: KubusSpace.s8), words],
            )
          : Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                column,
                const SizedBox(width: KubusSpace.s13),
                Expanded(child: words),
              ],
            ),
    );
  }
}
