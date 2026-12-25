import 'package:flutter/material.dart';

import '../../utils/kubus_family_tokens.dart';
import 'introduction_frame.dart';

@immutable
class IntroductionOptionRow {
  const IntroductionOptionRow({
    required this.id,
    required this.title,
    required this.description,
    required this.actionLabel,
    required this.onAction,
    this.icon,
    this.statusLabel,
  });

  final String id;
  final String title;
  final String description;
  final String actionLabel;
  final IntroductionAsyncCallback? onAction;
  final Widget? icon;
  final String? statusLabel;
}

/// Web3 wallet choices arrive as rows; this page owns no wallet behavior.
class WalletIntroductionPage extends StatelessWidget {
  const WalletIntroductionPage({
    super.key,
    required this.title,
    required this.rows,
    required this.actionFailureFallback,
    this.actionContent,
    this.laterLabel,
    this.onLater,
    this.stepIndex,
    this.stepCount,
    this.stepAnnouncement,
    this.onBack,
  });

  final String title;
  final List<IntroductionOptionRow> rows;
  final String actionFailureFallback;
  final Widget? actionContent;
  final String? laterLabel;
  final IntroductionAsyncCallback? onLater;
  final int? stepIndex;
  final int? stepCount;
  final String? stepAnnouncement;
  final VoidCallback? onBack;

  @override
  Widget build(BuildContext context) => IntroductionFrame(
        title: title,
        stepIndex: stepIndex,
        stepCount: stepCount,
        stepAnnouncement: stepAnnouncement,
        onBack: onBack,
        wideContent: true,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            actionContent ??
                IntroductionOptionList(
                  rows: rows,
                  failureFallback: actionFailureFallback,
                ),
            if (laterLabel != null && onLater != null) ...<Widget>[
              const SizedBox(height: KubusSpace.s21),
              IntroductionAsyncTextAction(
                key: const Key('introduction-wallet-later'),
                label: laterLabel!,
                failureFallback: actionFailureFallback,
                onPressed: onLater,
              ),
            ],
          ],
        ),
      );
}

class IntroductionOptionList extends StatelessWidget {
  const IntroductionOptionList({
    super.key,
    required this.rows,
    required this.failureFallback,
  });

  final List<IntroductionOptionRow> rows;
  final String failureFallback;

  @override
  Widget build(BuildContext context) {
    final type = KubusFamilyType.of(context);
    final narrow = MediaQuery.sizeOf(context).width <= 360 ||
        MediaQuery.textScalerOf(context).scale(1) >= 1.5;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        for (final row in rows) ...<Widget>[
          _option(row, type, narrow),
          const SizedBox(height: KubusSpace.s21),
        ],
      ],
    );
  }

  Widget _option(IntroductionOptionRow row, KubusFamilyType type, bool narrow) {
    final details = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        Text(row.title, style: type.rowTitle),
        const SizedBox(height: KubusSpace.s8),
        Text(row.description, style: type.small),
        if (row.statusLabel != null) ...<Widget>[
          const SizedBox(height: KubusSpace.s8),
          Semantics(
            liveRegion: true,
            label: row.statusLabel,
            child: Text(row.statusLabel!, style: type.smallStrong),
          ),
        ],
      ],
    );
    final action = IntroductionAsyncTextAction(
      key: ValueKey<String>('introduction-option:${row.id}'),
      label: row.actionLabel,
      failureFallback: failureFallback,
      onPressed: row.onAction,
    );
    final content = Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        if (row.icon != null) ...<Widget>[
          SizedBox.square(dimension: KubusSpace.s34, child: row.icon),
          const SizedBox(width: KubusSpace.s13),
        ],
        Expanded(child: details),
        if (!narrow) ...<Widget>[
          const SizedBox(width: KubusSpace.s13),
          ConstrainedBox(
            constraints: const BoxConstraints(minWidth: KubusSpace.s89),
            child: Align(
              alignment: AlignmentDirectional.topEnd,
              child: action,
            ),
          ),
        ],
      ],
    );
    if (!narrow) return content;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        content,
        const SizedBox(height: KubusSpace.s8),
        Align(alignment: AlignmentDirectional.centerStart, child: action),
      ],
    );
  }
}
