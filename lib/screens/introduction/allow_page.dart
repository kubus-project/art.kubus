import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../utils/design_tokens.dart';
import '../../utils/kubus_family_tokens.dart';
import '../../widgets/common/kubus_icon.dart';
import '../../widgets/kubus_button.dart';
import 'introduction_frame.dart';

enum IntroductionPermissionStatus { notAsked, allowed, refused, unavailable }

enum IntroductionAllowAction { openMap, backToWork, continueJourney }

@immutable
class IntroductionPermissionRow {
  const IntroductionPermissionRow({
    required this.id,
    required this.title,
    required this.description,
    required this.icon,
    required this.status,
    required this.statusLabel,
    required this.actionLabel,
    required this.failureSentence,
    required this.onAction,
  });

  final String id;
  final String title;
  final String description;
  final KubusGlyph icon;
  final IntroductionPermissionStatus status;
  final String statusLabel;
  final String actionLabel;
  final String failureSentence;
  final IntroductionAsyncCallback? onAction;
}

/// Optional permissions and the three-model map. Permission requests are
/// supplied as callbacks; this page never asks a platform API directly.
class AllowPage extends StatefulWidget {
  const AllowPage({
    super.key,
    required this.title,
    required this.permissionRows,
    required this.models,
    required this.selectedModelId,
    required this.finalAction,
    required this.finalActionLabel,
    required this.actionFailureFallback,
    required this.permissionNote,
    required this.onFinish,
    this.mapDescription = '',
    this.stepIndex,
    this.stepCount,
    this.stepAnnouncement,
    this.onBack,
  }) : assert(models.length == 3);

  final String title;
  final List<IntroductionPermissionRow> permissionRows;
  final List<IntroductionPersonaChoice> models;
  final String? selectedModelId;
  final IntroductionAllowAction finalAction;
  final String finalActionLabel;
  final String actionFailureFallback;
  final String permissionNote;
  final String mapDescription;
  final IntroductionAsyncCallback onFinish;
  final int? stepIndex;
  final int? stepCount;
  final String? stepAnnouncement;
  final VoidCallback? onBack;

  @override
  State<AllowPage> createState() => _AllowPageState();
}

class _AllowPageState extends State<AllowPage> {
  bool _paintAllModels = false;

  Future<String?> _finish() async {
    if (widget.finalAction == IntroductionAllowAction.openMap) {
      setState(() => _paintAllModels = true);
      if (!MediaQuery.disableAnimationsOf(context)) {
        await Future<void>.delayed(const Duration(milliseconds: 400));
      } else {
        await WidgetsBinding.instance.endOfFrame;
      }
      if (!mounted) return null;
    }
    return widget.onFinish();
  }

  @override
  Widget build(BuildContext context) => IntroductionFrame(
        title: widget.title,
        stepIndex: widget.stepIndex,
        stepCount: widget.stepCount,
        stepAnnouncement: widget.stepAnnouncement,
        onBack: widget.onBack,
        wideContent: true,
        desktopFrom: 900,
        desktopContentTop: 120,
        desktopContentMaxWidth: 610,
        desktopContentX: 500,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            for (final row in widget.permissionRows) ...<Widget>[
              _PermissionRow(row: row),
              const SizedBox(height: KubusSpace.s21),
            ],
            Text(
              widget.permissionNote,
              style: KubusFamilyType.of(context).small.copyWith(
                    color: KubusFamilyColors.of(context).secondary,
                  ),
            ),
            const SizedBox(height: KubusSpace.s21),
            Center(
              child: LayoutBuilder(
                builder: (context, constraints) {
                  final unit = math
                      .min(
                        20.0,
                        constraints.maxWidth /
                            (2 *
                                IntroductionMapGround.tileCount *
                                0.8660254037844386),
                      )
                      .toDouble();
                  return Semantics(
                    image: true,
                    label: widget.mapDescription,
                    child: ExcludeSemantics(
                      child: _mapPreview(unit),
                    ),
                  );
                },
              ),
            ),
            const SizedBox(height: KubusSpace.s34),
            IntroductionAsyncButton(
              key: const Key('introduction-allow-finish'),
              label: widget.finalActionLabel,
              failureFallback: widget.actionFailureFallback,
              onPressed: _finish,
            ),
          ],
        ),
      );

  Widget _mapPreview(double unit) {
    final paintAllModels =
        _paintAllModels || MediaQuery.disableAnimationsOf(context);
    final models = [
      for (final model in widget.models)
        IntroductionMapModel(
          id: model.id,
          modelCode: model.modelCode,
          category: model.category,
          steps: model.steps,
        ),
    ];
    return IntroductionModelMap(
      models: models,
      paintedModelIds: paintAllModels
          ? models.map((model) => model.id).toSet()
          : <String>{
              if (widget.selectedModelId != null) widget.selectedModelId!
            },
      unit: unit,
    );
  }
}

class _PermissionRow extends StatelessWidget {
  const _PermissionRow({required this.row});

  final IntroductionPermissionRow row;

  @override
  Widget build(BuildContext context) {
    final type = KubusFamilyType.of(context);
    final canAsk = row.status != IntroductionPermissionStatus.allowed &&
        row.status != IntroductionPermissionStatus.unavailable &&
        row.onAction != null;
    final titleAndDescription = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        Text(row.title, style: type.rowTitle),
        const SizedBox(height: KubusSpace.s8),
        Text(row.description, style: type.small),
      ],
    );
    final action = IntroductionAsyncButton(
      key: ValueKey<String>('introduction-permission:${row.id}'),
      label: row.actionLabel,
      failureFallback: row.failureSentence,
      onPressed: canAsk ? row.onAction : null,
      variant: KubusButtonVariant.secondary,
      isFullWidth: false,
      semanticsKey: ValueKey<String>(
        'introduction-permission-semantics:${row.id}',
      ),
    );
    final trailing = row.status == IntroductionPermissionStatus.allowed
        ? Semantics(
            liveRegion: true,
            label: row.statusLabel,
            child: Wrap(
              alignment: WrapAlignment.end,
              crossAxisAlignment: WrapCrossAlignment.center,
              spacing: KubusSpace.s8,
              children: <Widget>[
                KubusIcon(KubusGlyph.check, size: 24),
                Text(row.statusLabel, style: type.smallStrong),
              ],
            ),
          )
        : canAsk
            ? action
            : const SizedBox.shrink();
    final titleWidth = _measure(context, row.title, type.rowTitle);
    final descriptionWidth = _measure(context, row.description, type.small);
    final textRoom = math.max(titleWidth, descriptionWidth);
    final trailingWidth = row.status == IntroductionPermissionStatus.allowed
        ? 24 +
            KubusSpace.s8 +
            _measure(context, row.statusLabel, type.smallStrong)
        : canAsk
            ? math.max(
                KubusSpace.s89,
                _measure(
                      context,
                      row.actionLabel,
                      KubusTextStyles.actionLabel.copyWith(
                        fontSize: 17,
                        fontWeight: FontWeight.bold,
                      ),
                    ) +
                    2 * KubusSpace.s21 +
                    4,
              )
            : 0.0;
    final requiredWidth = KubusSpace.s34 +
        KubusSpace.s13 +
        textRoom +
        ((canAsk || row.status == IntroductionPermissionStatus.allowed)
            ? KubusSpace.s13 + trailingWidth
            : 0);
    return LayoutBuilder(
      key: ValueKey<String>('introduction-permission-row:${row.id}'),
      builder: (context, constraints) => constraints.maxWidth < requiredWidth
          ? Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    SizedBox.square(
                      dimension: KubusSpace.s34,
                      child: Center(child: KubusIcon(row.icon, size: 24)),
                    ),
                    const SizedBox(width: KubusSpace.s13),
                    Expanded(child: titleAndDescription),
                  ],
                ),
                if (canAsk ||
                    row.status ==
                        IntroductionPermissionStatus.allowed) ...<Widget>[
                  const SizedBox(height: KubusSpace.s8),
                  Align(
                    alignment: AlignmentDirectional.centerEnd,
                    child: ConstrainedBox(
                      constraints:
                          BoxConstraints(maxWidth: constraints.maxWidth),
                      child: trailing,
                    ),
                  ),
                ],
              ],
            )
          : Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                SizedBox.square(
                  dimension: KubusSpace.s34,
                  child: Center(child: KubusIcon(row.icon, size: 24)),
                ),
                const SizedBox(width: KubusSpace.s13),
                Expanded(child: titleAndDescription),
                if (canAsk ||
                    row.status == IntroductionPermissionStatus.allowed)
                  const SizedBox(width: KubusSpace.s13),
                if (canAsk ||
                    row.status == IntroductionPermissionStatus.allowed)
                  ConstrainedBox(
                    constraints: const BoxConstraints(minWidth: KubusSpace.s89),
                    child: Align(
                      alignment: AlignmentDirectional.topEnd,
                      child: trailing,
                    ),
                  ),
              ],
            ),
    );
  }

  double _measure(BuildContext context, String text, TextStyle style) {
    final painter = TextPainter(
      text: TextSpan(text: text, style: style),
      textDirection: Directionality.of(context),
      locale: Localizations.localeOf(context),
      textScaler: MediaQuery.textScalerOf(context),
      maxLines: 1,
    )..layout();
    final width = painter.width;
    painter.dispose();
    return width;
  }
}
