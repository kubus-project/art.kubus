import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../utils/kubus_family_tokens.dart';
import '../../widgets/common/kubus_whole_words.dart';
import 'introduction_frame.dart';
import 'introduction_model_drawing.dart';

/// Three mutually exclusive ways to take part. Nothing is selected until the
/// caller supplies a choice or the visitor presses one.
class YouPage extends StatelessWidget {
  const YouPage({
    super.key,
    required this.title,
    required this.groupLabel,
    required this.choices,
    required this.selectedId,
    required this.settingsNote,
    required this.requiredReason,
    required this.continueLabel,
    required this.saveFailureFallback,
    required this.onSelectionChanged,
    required this.onContinue,
    this.stepIndex,
    this.stepCount,
    this.stepAnnouncement,
    this.onBack,
  }) : assert(choices.length == 3);

  final String title;
  final String groupLabel;
  final List<IntroductionPersonaChoice> choices;
  final String? selectedId;
  final String settingsNote;
  final String requiredReason;
  final String continueLabel;
  final String saveFailureFallback;
  final ValueChanged<String> onSelectionChanged;
  final IntroductionAsyncCallback onContinue;
  final int? stepIndex;
  final int? stepCount;
  final String? stepAnnouncement;
  final VoidCallback? onBack;

  /// Up to here the drawn stair and the words under it fit the desktop page.
  static const double _stairTextScale = 1.3;

  @override
  Widget build(BuildContext context) {
    final desktop = KubusGrid.of(context).isDesktop;
    final textScale = MediaQuery.textScalerOf(context).scale(1);
    // Larger words need the whole line: the choices become a list.
    final listMode = MediaQuery.sizeOf(context).width <= 360 ||
        textScale >= 1.5 ||
        desktop && textScale > _stairTextScale;
    return IntroductionFrame(
      title: title,
      desktopChild: listMode ? null : _desktopContent(context),
      desktopContentTop: listMode ? 104 : 0,
      stepIndex: stepIndex,
      stepCount: stepCount,
      stepAnnouncement: stepAnnouncement,
      onBack: onBack,
      wideContent: true,
      desktopTitleTop: 268,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Semantics(
            key: const Key('introduction-you-radio-group'),
            container: true,
            explicitChildNodes: true,
            label: groupLabel,
            child: listMode
                ? _choiceList(context)
                : LayoutBuilder(
                    builder: (context, constraints) =>
                        _choiceStair(context, constraints.maxWidth),
                  ),
          ),
          const SizedBox(height: KubusSpace.s34),
          if (selectedId != null) ...<Widget>[
            Text(
              choices
                  .firstWhere((choice) => choice.id == selectedId)
                  .description,
              style: KubusFamilyType.of(context).lede,
            ),
            const SizedBox(height: KubusSpace.s21),
          ],
          Text(
            settingsNote,
            style: KubusFamilyType.of(context).small.copyWith(
                  color: KubusFamilyColors.of(context).secondary,
                ),
          ),
          const SizedBox(height: KubusSpace.s21),
          IntroductionAsyncButton(
            key: const Key('introduction-you-continue'),
            label: continueLabel,
            failureFallback: saveFailureFallback,
            onPressed: selectedId == null ? null : onContinue,
            disabledReason: selectedId == null ? requiredReason : null,
          ),
        ],
      ),
    );
  }

  Widget _desktopContent(BuildContext context) => LayoutBuilder(
        builder: (context, constraints) {
          final type = KubusFamilyType.of(context);
          final positions = <Widget>[];
          // Three columns, drawn 286 wide.
          const gap = KubusSpace.s21;
          final column = math.min(286.0, (constraints.maxWidth - 2 * gap) / 3);
          final scale = column / 286;
          // The three titles keep one size, in which their longest word is
          // whole.
          final titleStyle = kubusWholeWordsStyle(
              context,
              choices.map((choice) => choice.title).join(' '),
              type.numeral,
              column);
          for (final (index, choice) in choices.indexed) {
            final unit = (choice.steps > 1 ? 34 : 42) * scale;
            final drawingSize = IntroductionModelDrawing.sizeFor(
              choice.id,
              choice.modelCode,
              choice.steps,
              unit,
              selectedId == choice.id,
            );
            final baseline = 560 - index * 90 * scale;
            positions.add(
              Positioned(
                left: index * (column + gap),
                top: baseline - drawingSize.height - 40,
                width: column,
                child: _PersonaRadio(
                  choice: choice,
                  selected: selectedId == choice.id,
                  onPressed: () => onSelectionChanged(choice.id),
                  horizontal: false,
                  titleStyle: titleStyle,
                  subtitleStyle: type.body,
                  unit: unit,
                ),
              ),
            );
          }
          final selected = selectedId == null
              ? null
              : choices.firstWhere((choice) => choice.id == selectedId);
          return ConstrainedBox(
            constraints: BoxConstraints(
              minWidth: constraints.maxWidth,
              minHeight: 900,
            ),
            child: Stack(
              clipBehavior: Clip.none,
              children: <Widget>[
                ...positions,
                // The words stand under the drawings and the button under the
                // words: larger text moves it down and nothing is covered.
                Padding(
                  padding: const EdgeInsets.only(top: 627),
                  child: SizedBox(
                    width: 500,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: <Widget>[
                        ConstrainedBox(
                          constraints: const BoxConstraints(minHeight: 99),
                          child: selected == null
                              ? null
                              : Padding(
                                  padding: const EdgeInsets.only(
                                      bottom: KubusSpace.s13),
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: <Widget>[
                                      Text(
                                        selected.description,
                                        style:
                                            type.lede.copyWith(height: 28 / 21),
                                      ),
                                      const SizedBox(height: KubusSpace.s8),
                                      Text(settingsNote, style: type.small),
                                    ],
                                  ),
                                ),
                        ),
                        SizedBox(
                          width: 400,
                          child: IntroductionAsyncButton(
                            key: const Key('introduction-you-continue'),
                            label: continueLabel,
                            failureFallback: saveFailureFallback,
                            onPressed: selected == null ? null : onContinue,
                            disabledReason:
                                selected == null ? requiredReason : null,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          );
        },
      );

  Widget _choiceList(BuildContext context) {
    final type = KubusFamilyType.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        for (final choice in choices)
          _PersonaRadio(
            choice: choice,
            selected: selectedId == choice.id,
            onPressed: () => onSelectionChanged(choice.id),
            horizontal: true,
            titleStyle: type.subheading,
          ),
      ],
    );
  }

  Widget _choiceStair(BuildContext context, double width) {
    final colors = KubusFamilyColors.of(context);
    final type = KubusFamilyType.of(context);
    final gap = KubusGrid.of(context).gap;
    final columnWidth = (width - 2 * gap) / 3;
    final unit = math.min(42.0, math.max(17.0, columnWidth * 0.15));
    // One size for the three titles, in which their longest word is whole.
    final titleStyle = kubusWholeWordsStyle(
        context,
        choices.map((choice) => choice.title).join(' '),
        type.subheading,
        columnWidth);
    final topStep = (columnWidth + gap) * 0.5773502691896257;
    final maxTop = 2 * topStep;
    final itemHeight = choices.fold<double>(0, (height, choice) {
      final choiceUnit = unit * (choice.steps > 1 ? 0.8 : 1);
      final drawingHeight = IntroductionModelDrawing.sizeFor(
        choice.id,
        choice.modelCode,
        choice.steps,
        choiceUnit,
        selectedId == choice.id,
      ).height;
      return math.max(height, drawingHeight + KubusSpace.s89);
    });
    return SizedBox(
      height: maxTop + itemHeight,
      child: Stack(
        clipBehavior: Clip.none,
        children: <Widget>[
          for (final (index, choice) in choices.indexed)
            Positioned(
              left: index * (columnWidth + gap),
              top: maxTop - index * topStep,
              width: columnWidth,
              child: _PersonaRadio(
                choice: choice,
                selected: selectedId == choice.id,
                onPressed: () => onSelectionChanged(choice.id),
                horizontal: false,
                titleStyle: titleStyle.copyWith(
                  color:
                      selectedId == choice.id ? colors.ink : colors.secondary,
                ),
                unit: unit * (choice.steps > 1 ? 0.8 : 1),
              ),
            ),
        ],
      ),
    );
  }
}

class _PersonaRadio extends StatelessWidget {
  const _PersonaRadio({
    required this.choice,
    required this.selected,
    required this.onPressed,
    required this.horizontal,
    required this.titleStyle,
    this.subtitleStyle,
    this.unit = 17,
  });

  final IntroductionPersonaChoice choice;
  final bool selected;
  final VoidCallback onPressed;
  final bool horizontal;
  final TextStyle titleStyle;
  final TextStyle? subtitleStyle;
  final double unit;

  @override
  Widget build(BuildContext context) {
    final colors = KubusFamilyColors.of(context);
    final type = KubusFamilyType.of(context);
    final drawing = IntroductionModelDrawing(
      key: ValueKey<String>('introduction-persona-model:${choice.id}'),
      id: choice.id,
      code: choice.modelCode,
      category: choice.category,
      steps: choice.steps,
      unit: unit,
      earned: selected,
      arriving: selected,
    );
    final words = Column(
      crossAxisAlignment:
          horizontal ? CrossAxisAlignment.start : CrossAxisAlignment.center,
      children: <Widget>[
        Text(
          choice.title,
          style: titleStyle.copyWith(
            color: selected ? colors.ink : colors.secondary,
          ),
          textAlign: TextAlign.center,
        ),
        const SizedBox(height: KubusSpace.s8),
        Text(
          choice.subtitle,
          style: (subtitleStyle ?? type.small).copyWith(
            color: selected ? colors.ink : colors.secondary,
            height: subtitleStyle == null ? 19 / 15 : null,
          ),
          textAlign: horizontal ? TextAlign.start : TextAlign.center,
        ),
      ],
    );
    return Semantics(
      label: choice.title,
      inMutuallyExclusiveGroup: true,
      checked: selected,
      selected: selected,
      onTap: onPressed,
      child: ExcludeSemantics(
        child: InkWell(
          onTap: onPressed,
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 44, minWidth: 44),
            child: Padding(
              padding: horizontal
                  ? const EdgeInsets.symmetric(vertical: KubusSpace.s8)
                  : EdgeInsets.zero,
              child: horizontal
                  ? Row(
                      crossAxisAlignment: CrossAxisAlignment.center,
                      children: <Widget>[
                        SizedBox(
                            width: KubusSpace.s55,
                            child: Center(child: drawing)),
                        const SizedBox(width: KubusSpace.s13),
                        Expanded(child: words),
                      ],
                    )
                  : Column(
                      mainAxisSize: MainAxisSize.min,
                      children: <Widget>[
                        Center(child: drawing),
                        const SizedBox(height: KubusSpace.s8),
                        words,
                      ],
                    ),
            ),
          ),
        ),
      ),
    );
  }
}
