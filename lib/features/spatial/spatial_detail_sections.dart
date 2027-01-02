import 'package:flutter/material.dart';

import '../../l10n/app_localizations.dart';
import '../../services/spatial_library_store.dart';
import '../../utils/node_state_presentation.dart';
import '../../utils/design_tokens.dart';
import '../../utils/kubus_family_tokens.dart';
import '../../widgets/inline_loading.dart';
import '../../widgets/spatial/spatial_library_parts.dart';
import 'spatial_failure_messages.dart';
import 'spatial_status_presentation.dart';

/// A titled group of facts on the record page.
class SpatialDetailSection extends StatelessWidget {
  const SpatialDetailSection({
    super.key,
    required this.title,
    required this.children,
  });

  final String title;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        Semantics(
          header: true,
          child: Text(title, style: KubusFamilyType.of(context).section),
        ),
        const SizedBox(height: KubusSpace.s13),
        ...children,
      ],
    );
  }
}

/// A fact as label and value in two columns.
class SpatialDetailMetric extends StatelessWidget {
  const SpatialDetailMetric({
    super.key,
    required this.label,
    required this.value,
    this.strong = false,
  });

  final String label;
  final String value;

  /// Marks the row of the record on screen.
  final bool strong;

  @override
  Widget build(BuildContext context) {
    final type = KubusFamilyType.of(context);
    return Padding(
      padding: const EdgeInsets.only(bottom: KubusSpace.s8),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Expanded(
            child: Text(label, style: strong ? type.smallStrong : type.small),
          ),
          const SizedBox(width: KubusSpace.s13),
          Expanded(child: Text(value, style: type.smallStrong)),
        ],
      ),
    );
  }
}

/// The capture-quality block: what was actually recorded.
class SpatialCaptureQuality extends StatelessWidget {
  const SpatialCaptureQuality({super.key, required this.record});

  final SpatialLibraryRecord record;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final coverage = _coverageFraction;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        if (coverage != null)
          SpatialDetailMetric(
            label: l10n.spatialLibraryCoverage,
            value: l10n.spatialLibraryCoveragePercent((coverage * 100).round()),
          ),
        SpatialDetailMetric(
          label: l10n.spatialLibraryTrackedViews,
          value: '${record.sampleCount}',
        ),
        SpatialDetailMetric(
          label: l10n.spatialLibraryDepthLabel,
          value: record.hasDepth
              ? l10n.spatialLibraryDepthAvailable
              : l10n.spatialLibraryDepthUnavailable,
        ),
        SpatialDetailMetric(
          label: l10n.spatialLibraryRawSource,
          value: record.rawPresent
              ? NodeStatePresentation.formatBytes(record.sourceBytes,
                  locale: l10n.localeName)
              : l10n.spatialLibraryRawSourceDeleted,
        ),
        SpatialDetailMetric(
          label: l10n.spatialLibraryCapturedOnLabel,
          value: MaterialLocalizations.of(context)
              .formatMediumDate(record.capturedAt.toLocal()),
        ),
      ],
    );
  }

  /// Coverage as recorded at capture time, or null when it was never measured.
  ///
  /// Never inferred from the sample count: a hundred frames from one spot is
  /// not good coverage, and saying otherwise would be a lie the pipeline can
  /// not back up.
  double? get _coverageFraction {
    final raw = record.coverageMetadata['progress'];
    final value = raw is num ? raw.toDouble() : double.tryParse('$raw');
    if (value == null || value.isNaN) return null;
    return value.clamp(0.0, 1.0).toDouble();
  }
}

/// Where the record stands, in a sentence: the state, a line of work, what
/// failed and what can be repeated.
class SpatialProcessingStatus extends StatelessWidget {
  const SpatialProcessingStatus({super.key, required this.record});

  final SpatialLibraryRecord record;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final type = KubusFamilyType.of(context);
    final request = record.networkRequest;
    final status = SpatialStatusPresentation.forRecord(l10n, record);
    final failure = SpatialFailureMessages.reason(l10n, record.lastErrorCode);
    final repairable = record.rawPresent &&
        SpatialFailureMessages.isRepairableUpload(record.lastErrorCode);
    final showsStatus = record.isBusy ||
        record.hasActiveNetworkRequest ||
        record.hasLocalResult ||
        record.processingState == SpatialLibraryProcessingState.failedRetryable;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        SpatialStateLine(status.label, status.accent(context)),
        if (!showsStatus)
          Text(l10n.spatialLibraryNotProcessed, style: type.small),
        if (status.busy || status.progress != null) ...<Widget>[
          const SizedBox(height: KubusSpace.s8),
          // Measured where the pipeline reports a fraction, indeterminate
          // where it does not. A fabricated percentage is worse than none.
          InlineLoading(
            height: KubusSizes.meterStandard,
            progress: status.progress,
            animate: status.progress == null,
            color: status.accent(context),
          ),
        ],
        if (request != null && request.providerLabel != null) ...<Widget>[
          const SizedBox(height: KubusSpace.s13),
          SpatialDetailMetric(
            label: l10n.spatialProviderLabel,
            value: request.providerLabel!,
          ),
          if (request.queuedAhead != null)
            SpatialDetailMetric(
              label: l10n.spatialProviderQueueAhead(request.queuedAhead!),
              value: request.providerTier ?? l10n.spatialProviderNoEstimate,
            ),
          if (request.estimatedDurationSeconds != null)
            SpatialDetailMetric(
              label: l10n.spatialProviderEstimatedDuration(
                (request.estimatedDurationSeconds! / 60).ceil(),
              ),
              value: request.estimatedCostKub8 == null
                  ? l10n.spatialProviderNoEstimate
                  : l10n.spatialProviderEstimatedCost(
                      request.estimatedCostKub8!.toStringAsFixed(2),
                    ),
            ),
        ],
        if (record.hasStaleResult) ...<Widget>[
          const SizedBox(height: KubusSpace.s13),
          Text(l10n.spatialLibraryStaleResultWarning, style: type.body),
        ],
        if (failure != null) ...<Widget>[
          const SizedBox(height: KubusSpace.s13),
          Text(failure, style: type.body),
          // An unfinished upload is the one failure with a remedy the app can
          // name: the source is still here, so what is missing can be sent.
          // Saying that is the difference between a dead end and a next step.
          if (repairable && record.totalFiles > 0) ...<Widget>[
            const SizedBox(height: KubusSpace.s8),
            Text(
              l10n.spatialUploadIncompleteBody(
                (record.totalFiles - record.uploadedFiles).clamp(
                  1,
                  record.totalFiles,
                ),
              ),
              style: type.body,
            ),
            Text(
              l10n.spatialUploadAvailableFiles(
                record.uploadedFiles,
                record.totalFiles,
              ),
              style: type.small,
            ),
          ],
          if (record.rawPresent) ...<Widget>[
            const SizedBox(height: KubusSpace.s8),
            Text(l10n.spatialFailureRawIntact, style: type.small),
          ],
        ],
      ],
    );
  }
}
