import 'package:flutter/material.dart';

import '../../utils/kubus_family_tokens.dart';
import 'introduction_frame.dart';
import 'wallet_page.dart';

/// Backup status and its Later action arrive as values.
class BackupIntroductionPage extends StatelessWidget {
  const BackupIntroductionPage({
    super.key,
    required this.title,
    required this.rows,
    required this.laterLabel,
    required this.actionFailureFallback,
    required this.onLater,
    this.stepIndex,
    this.stepCount,
    this.stepAnnouncement,
    this.onBack,
  });

  final String title;
  final List<IntroductionOptionRow> rows;
  final String laterLabel;
  final String actionFailureFallback;
  final IntroductionAsyncCallback onLater;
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
        desktopFrom: 900,
        desktopContentTop: 120,
        desktopContentMaxWidth: 610,
        desktopContentX: 500,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            IntroductionOptionList(
              rows: rows,
              failureFallback: actionFailureFallback,
            ),
            const SizedBox(height: KubusSpace.s21),
            IntroductionAsyncTextAction(
              key: const Key('introduction-backup-later'),
              label: laterLabel,
              failureFallback: actionFailureFallback,
              onPressed: onLater,
            ),
          ],
        ),
      );
}
