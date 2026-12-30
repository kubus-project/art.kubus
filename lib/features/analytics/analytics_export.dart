import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:share_plus/share_plus.dart';

import '../../l10n/app_localizations.dart';
import '../../widgets/kubus_snackbar.dart';

class AnalyticsExport {
  const AnalyticsExport._();

  static String summaryText({
    required String title,
    required String metricLabel,
    required String timeframe,
    String? periodLabel,
    required String totalValue,
    required String changeValue,
    required AppLocalizations l10n,
  }) {
    final buffer = StringBuffer()
      ..writeln(title)
      ..writeln(l10n.analyticsShareMetricValue(metricLabel))
      ..writeln(
        l10n.analyticsSharePeriodValue(
          periodLabel ?? timeframe.toUpperCase(),
        ),
      )
      ..writeln(l10n.analyticsShareTotalValue(totalValue))
      ..writeln(l10n.analyticsShareChangeValue(changeValue));
    return buffer.toString();
  }

  static String csvText({
    required List<String> labels,
    required List<double> values,
    required List<double> previousValues,
  }) {
    final buffer = StringBuffer()..writeln('bucket,value,previous');
    for (var index = 0; index < values.length; index += 1) {
      final current = values[index].toStringAsFixed(0);
      final previous = index < previousValues.length
          ? previousValues[index].toStringAsFixed(0)
          : '0';
      final label = index < labels.length ? labels[index] : index.toString();
      buffer.write('${_cell(label)},$current,$previous\n');
    }
    return buffer.toString();
  }

  /// A comma inside a label would start another column.
  static String _cell(String value) => value.contains(RegExp(r'[",\r\n]'))
      ? '"${value.replaceAll('"', '""')}"'
      : value;

  /// The name of the exported file: what it holds, in letters every system
  /// takes.
  static String csvFileName(String title, String metricLabel) {
    final name = '$title $metricLabel'
        .replaceAll(RegExp(r'[\\/:*?"<>|\x00-\x1f]+'), ' ')
        .replaceAll(RegExp(r'\s+'), ' ')
        .trim();
    return '$name.csv';
  }

  static Future<void> shareSummary(
    BuildContext context, {
    required String title,
    required String metricLabel,
    required String timeframe,
    String? periodLabel,
    required String totalValue,
    required String changeValue,
  }) async {
    final messenger = ScaffoldMessenger.of(context);
    final scheme = Theme.of(context).colorScheme;
    final l10n = AppLocalizations.of(context)!;
    final text = summaryText(
      title: title,
      metricLabel: metricLabel,
      timeframe: timeframe,
      periodLabel: periodLabel,
      totalValue: totalValue,
      changeValue: changeValue,
      l10n: l10n,
    );

    try {
      await SharePlus.instance.share(ShareParams(text: text, subject: title));
    } catch (_) {
      if (!context.mounted) return;
      messenger.showKubusSnackBar(
        SnackBar(
          content: Text(l10n.analyticsShareUnavailable),
          backgroundColor: scheme.error,
        ),
      );
    }
  }

  static Future<void> exportCsv(
    BuildContext context, {
    required String title,
    required String metricLabel,
    required List<String> labels,
    required List<double> values,
    required List<double> previousValues,
    required bool hasData,
  }) async {
    final messenger = ScaffoldMessenger.of(context);
    final scheme = Theme.of(context).colorScheme;
    final l10n = AppLocalizations.of(context)!;
    if (!hasData) {
      messenger.showKubusSnackBar(
        SnackBar(
          content: Text(l10n.analyticsExportNoDataToast),
          backgroundColor: scheme.error,
        ),
      );
      return;
    }

    final fileName = csvFileName(title, metricLabel);
    final box = context.findRenderObject() as RenderBox?;
    try {
      // A file, which a table program opens; as plain text a browser would
      // put it into a mail.
      await SharePlus.instance.share(
        ShareParams(
          files: [
            XFile.fromData(
              // The mark in front tells a table program that this is UTF-8.
              utf8.encode('\ufeff${csvText(
                labels: labels,
                values: values,
                previousValues: previousValues,
              )}'),
              mimeType: 'text/csv',
              name: fileName,
            ),
          ],
          fileNameOverrides: [fileName],
          subject: l10n.analyticsExportSubjectLabel(title, metricLabel),
          sharePositionOrigin: box == null || !box.hasSize
              ? null
              : box.localToGlobal(Offset.zero) & box.size,
        ),
      );
    } catch (_) {
      if (!context.mounted) return;
      messenger.showKubusSnackBar(
        SnackBar(
          content: Text(l10n.analyticsExportFailedToast),
          backgroundColor: scheme.error,
        ),
      );
    }
  }
}
