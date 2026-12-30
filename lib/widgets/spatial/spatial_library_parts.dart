import 'package:flutter/material.dart';

import '../../features/spatial/spatial_artwork_thumbnail.dart';
import '../../features/spatial/spatial_failure_messages.dart';
import '../../features/spatial/spatial_record_actions.dart';
import '../../features/spatial/spatial_record_presentation.dart';
import '../../features/spatial/spatial_status_presentation.dart';
import '../../l10n/app_localizations.dart';
import '../../models/artwork.dart';
import '../../services/spatial_library_store.dart';
import '../../utils/kubus_family_tokens.dart';
import '../common/kubus_family_brand.dart';
import '../common/kubus_offset_block.dart';
import '../common/kubus_pressable.dart';
import '../common/kubus_tap_area.dart';
import '../kubus_button.dart';

/// The action's name, made specific by what actually failed.
///
/// "Try again" is the wrong promise for an upload that did not finish: the
/// processor was never the problem and nothing about it will be retried.
/// What happens is that the missing files are sent.
String spatialActionLabel(
  AppLocalizations l10n,
  SpatialLibraryAction action,
  SpatialLibraryRecord record,
) {
  if (action == SpatialLibraryAction.retryProcessing &&
      record.rawPresent &&
      SpatialFailureMessages.isRepairableUpload(record.lastErrorCode)) {
    return l10n.spatialUploadResume;
  }
  return switch (action) {
    SpatialLibraryAction.continueCapture => l10n.spatialLibraryContinueCapture,
    SpatialLibraryAction.newRevision => l10n.spatialLibraryNewRevision,
    SpatialLibraryAction.editAssociation => l10n.spatialLibraryEditAssociation,
    SpatialLibraryAction.editMetadata => l10n.spatialLibraryEditMetadata,
    SpatialLibraryAction.process => l10n.spatialLibraryProcessScene,
    SpatialLibraryAction.cancelProcessingRequest =>
      l10n.spatialLibraryCancelRequest,
    SpatialLibraryAction.retryProcessing => l10n.spatialLibraryRetryProcessing,
    SpatialLibraryAction.changeProcessor => l10n.spatialLibraryChangeProcessor,
    SpatialLibraryAction.viewResult => l10n.spatialLibraryViewResult,
    SpatialLibraryAction.publish => l10n.spatialLibraryPublish,
    SpatialLibraryAction.viewPublicArchive =>
      l10n.spatialLibraryViewPublicArchive,
    SpatialLibraryAction.share => l10n.spatialLibraryShare,
    SpatialLibraryAction.deleteRaw => l10n.spatialLibraryDeleteRaw,
    SpatialLibraryAction.deleteProcessed => l10n.spatialLibraryDeleteProcessed,
    SpatialLibraryAction.deleteLocalRecord => l10n.spatialLibraryDeleteRecord,
  };
}

/// State in words behind its 13 px square, which alone carries the colour.
class SpatialStateLine extends StatelessWidget {
  const SpatialStateLine(this.label, this.color, {super.key, this.style});

  final String label;
  final Color color;
  final TextStyle? style;

  @override
  Widget build(BuildContext context) {
    final text = style ?? KubusFamilyType.of(context).body;
    final line = MediaQuery.textScalerOf(context).scale(text.fontSize!) *
        (text.height ?? 1.2);
    return Row(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        Padding(
          padding: EdgeInsets.only(
              top: ((line - KubusSpace.s13) / 2).clamp(0, double.infinity)),
          child: ColoredBox(
            color: color,
            child: const SizedBox.square(dimension: KubusSpace.s13),
          ),
        ),
        const SizedBox(width: KubusSpace.s8),
        Flexible(child: Text(label, style: text)),
      ],
    );
  }
}

/// A picture as wide as the phone, past the page's gutters. Elsewhere it keeps
/// the reading column.
class SpatialFullWidth extends StatelessWidget {
  const SpatialFullWidth({super.key, required this.builder, this.height});

  /// Null gives the picture's 2:1.
  final double? height;
  final Widget Function(double width, double height) builder;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
        builder: (context, constraints) {
          final width = KubusGrid.of(context).isPhone
              ? MediaQuery.sizeOf(context).width
              : constraints.maxWidth;
          final tall = height ?? width / 2;
          return SizedBox(
            height: tall,
            child: OverflowBox(
              minWidth: width,
              maxWidth: width,
              child: builder(width, tall),
            ),
          );
        },
      );
}

/// The newest or working recording: its picture, and on the picture's lower
/// left edge a paper block with the name, the state and the one next step.
class SpatialLeadRecord extends StatelessWidget {
  const SpatialLeadRecord({
    super.key,
    required this.record,
    required this.display,
    required this.artwork,
    required this.onOpen,
    required this.onAction,
  });

  final SpatialLibraryRecord record;
  final SpatialRecordDisplay display;
  final Artwork? artwork;
  final VoidCallback onOpen;
  final ValueChanged<SpatialLibraryAction> onAction;

  static const double _blockWidth = 420;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final type = KubusFamilyType.of(context);
    final grid = KubusGrid.of(context);
    final status = SpatialStatusPresentation.forRecord(l10n, record);
    final state = record.isPublished && record.version != null
        ? '${status.label} · '
            '${l10n.spatialLibraryVersionLabel(record.version!)}'
        : status.label;
    // The same decision as the record page's ink action.
    final next = SpatialRecordActions.of(record).primary;
    final about = <String>[
      display.title,
      if (display.subtitle != null) display.subtitle!,
      if (display.markerLabel != null) display.markerLabel!,
      state,
    ];

    return LayoutBuilder(
      builder: (context, constraints) {
        final width = grid.isPhone
            ? MediaQuery.sizeOf(context).width
            : constraints.maxWidth;
        final overlap = width / 2 - KubusSpace.s21;
        return Stack(
          clipBehavior: Clip.none,
          children: <Widget>[
            Positioned(
              top: 0,
              left: 0,
              right: 0,
              child: SpatialFullWidth(
                builder: (_, __) => KubusTapArea(
                  onTap: onOpen,
                  child: SpatialArtworkThumbnail(
                    record: record,
                    capturePath: display.thumbnailPath,
                    artwork: artwork,
                    semanticLabel: display.artworkLabel,
                  ),
                ),
              ),
            ),
            Padding(
              padding: EdgeInsets.only(
                top: overlap,
                left: grid.isPhone ? 0 : KubusSpace.s21,
                right: KubusSpace.s34,
                bottom: KubusOffsetBlock.depthOf(context),
              ),
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: _blockWidth),
                child: KubusOffsetBlock(
                  child: Padding(
                    padding: const EdgeInsets.all(KubusSpace.s13),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: <Widget>[
                        KubusPressable(
                          label: about.join(', '),
                          onPressed: onOpen,
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: <Widget>[
                              KubusFamilyBrandText(
                                display.title,
                                style: type.subheading,
                              ),
                              if (display.subtitle != null)
                                Text(display.subtitle!, style: type.small),
                              if (display.markerLabel != null)
                                Text(display.markerLabel!, style: type.small),
                              const SizedBox(height: KubusSpace.s8),
                              SpatialStateLine(state, status.accent(context)),
                            ],
                          ),
                        ),
                        if (next != null) ...<Widget>[
                          const SizedBox(height: KubusSpace.s13),
                          KubusButton(
                            form: true,
                            isFullWidth: true,
                            label: spatialActionLabel(l10n, next, record),
                            onPressed: () => onAction(next),
                          ),
                        ],
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ],
        );
      },
    );
  }
}

/// The filters as a line of words; the current one is ink behind its square.
class SpatialFilterLine extends StatelessWidget {
  const SpatialFilterLine({
    super.key,
    required this.labels,
    required this.index,
    required this.onChanged,
  });

  final List<String> labels;
  final int index;
  final ValueChanged<int> onChanged;

  @override
  Widget build(BuildContext context) {
    final type = KubusFamilyType.of(context);
    final colors = KubusFamilyColors.of(context);
    final words = <Widget>[
      for (var i = 0; i < labels.length; i++)
        KubusPressable(
          label: labels[i],
          selected: i == index,
          focusGap: 0,
          onPressed: () => onChanged(i),
          child: ConstrainedBox(
            constraints: const BoxConstraints(minWidth: 44, minHeight: 44),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                if (i == index) ...<Widget>[
                  ColoredBox(
                    color: colors.ink,
                    child: const SizedBox.square(dimension: KubusSpace.s13),
                  ),
                  const SizedBox(width: KubusSpace.s8),
                ],
                Text(
                  labels[i],
                  style: i == index
                      ? type.control
                      : type.control.copyWith(color: colors.secondary),
                ),
              ],
            ),
          ),
        ),
    ];
    // In the narrow title column the words stand under each other; on a phone
    // the line scrolls and crops its last word.
    if (KubusGrid.of(context).isDesktop) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: words,
      );
    }
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: Row(spacing: KubusSpace.s21, children: words),
    );
  }
}
