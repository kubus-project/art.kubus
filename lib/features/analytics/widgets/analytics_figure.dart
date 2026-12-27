import 'dart:async';

import 'package:flutter/material.dart';

import '../../../l10n/app_localizations.dart';
import '../../../utils/kubus_color_roles.dart';
import '../../../utils/kubus_family_tokens.dart';
import '../../../widgets/common/kubus_flat_tap.dart';
import '../../../widgets/common/kubus_icon.dart';
import '../../../widgets/common/kubus_sheet.dart';
import '../../../widgets/home/home_parts.dart';
import '../../../widgets/inline_loading.dart';
import '../analytics_view_models.dart';

/// The chosen figure, large, with the others as ruled rows under it.
class AnalyticsFigure extends StatelessWidget {
  const AnalyticsFigure({
    super.key,
    required this.chosen,
    required this.others,
    required this.isLoading,
    required this.onChosen,
    this.onAll,
  });

  final AnalyticsFigureData chosen;
  final List<AnalyticsFigureData> others;
  final bool isLoading;
  final ValueChanged<String> onChosen;

  /// Null while every figure already stands on the page.
  final VoidCallback? onAll;

  @override
  Widget build(BuildContext context) {
    final type = KubusFamilyType.of(context);
    final scaler = MediaQuery.textScalerOf(context);
    final rule = KubusColorRoles.of(context).rule;
    // The count and its loading squares take the same room.
    Widget count(String value, TextStyle style) => SizedBox(
          height: scaler.scale(style.fontSize!) * style.height!,
          child: isLoading
              ? Align(
                  alignment: AlignmentDirectional.centerStart,
                  child: InlineLoading.square(
                    color: KubusFamilyColors.of(context).ink,
                    semanticLabel: AppLocalizations.of(context)!.commonLoading,
                  ),
                )
              : FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: AlignmentDirectional.centerStart,
                  child: Text(value, style: style, maxLines: 1),
                ),
        );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        Column(
          key: const ValueKey<String>('analytics-chosen-figure'),
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Text(chosen.title, style: type.subheading),
            const SizedBox(height: KubusSpace.s8),
            count(chosen.value, type.numeralLarge),
            const SizedBox(height: KubusSpace.s8),
            Text(chosen.description, style: type.small),
          ],
        ),
        if (others.isNotEmpty) const SizedBox(height: KubusSpace.s21),
        for (final figure in others)
          KubusFlatTap(
            key: ValueKey<String>('analytics-figure-${figure.metricId}'),
            onTap: () => onChosen(figure.metricId),
            semanticLabel:
                isLoading ? figure.title : '${figure.title}, ${figure.value}',
            child: Container(
              constraints: const BoxConstraints(minHeight: KubusSpace.s55),
              padding: const EdgeInsets.symmetric(vertical: KubusSpace.s8),
              decoration: BoxDecoration(
                border: Border(bottom: BorderSide(color: rule)),
              ),
              child: Row(
                children: <Widget>[
                  Expanded(child: Text(figure.title, style: type.body)),
                  const SizedBox(width: KubusSpace.s13),
                  isLoading
                      ? InlineLoading.square(
                          color: KubusFamilyColors.of(context).ink,
                        )
                      : Text(figure.value, style: type.rowTitle),
                ],
              ),
            ),
          ),
        if (onAll != null)
          Align(
            alignment: AlignmentDirectional.centerStart,
            child: HomeLink(
              AppLocalizations.of(context)!.analyticsAllFigures,
              onAll!,
              start: true,
            ),
          ),
      ],
    );
  }
}

/// Every figure this viewer may see; picking one closes the sheet.
void showAnalyticsFiguresSheet({
  required BuildContext context,
  required List<AnalyticsFigureData> figures,
  required String chosenId,
  required ValueChanged<String> onChosen,
}) {
  unawaited(showKubusSheet<void>(
    context: context,
    title: AppLocalizations.of(context)!.analyticsAllFigures,
    builder: (sheetContext) {
      final type = KubusFamilyType.of(sheetContext);
      return Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          for (final figure in figures)
            Material(
              type: MaterialType.transparency,
              child: KubusFlatTap(
                key: ValueKey<String>('analytics-option-${figure.metricId}'),
                selected: figure.metricId == chosenId,
                onTap: () {
                  Navigator.of(sheetContext).pop();
                  onChosen(figure.metricId);
                },
                child: ConstrainedBox(
                  constraints: const BoxConstraints(minHeight: KubusSpace.s55),
                  child: Padding(
                    padding:
                        const EdgeInsets.symmetric(vertical: KubusSpace.s8),
                    child: Row(
                      children: <Widget>[
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: <Widget>[
                              Text(figure.title, style: type.rowTitle),
                              Text(figure.description, style: type.small),
                            ],
                          ),
                        ),
                        const SizedBox(width: KubusSpace.s13),
                        // The check keeps its room, so no words move.
                        SizedBox(
                          width: 24,
                          child: figure.metricId == chosenId
                              ? const KubusIcon(KubusGlyph.check)
                              : null,
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
        ],
      );
    },
  ));
}
