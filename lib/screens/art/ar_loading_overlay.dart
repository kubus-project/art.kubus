import 'package:flutter/material.dart';

import '../../l10n/app_localizations.dart';
import '../../utils/design_tokens.dart';
import '../../utils/kubus_family_tokens.dart';
import '../../widgets/app_loading.dart';

/// A single line of localized status copy in an AR loading group.
class ArLoadingStatusLine {
  const ArLoadingStatusLine({
    required this.text,
    required this.style,
    this.textAlign = TextAlign.center,
  });

  final String text;
  final TextStyle style;
  final TextAlign textAlign;
}

/// Loading artwork and status copy for a bounded AR surface.
///
/// The drawing uses the height left after the status copy and its gap. The
/// status is measured with the active locale and text scaler so scrolling is
/// added only when that copy alone is taller than the body.
class ArLoadingLayout extends StatelessWidget {
  const ArLoadingLayout({
    super.key,
    required this.drawing,
    required this.statusLines,
    this.drawingStatusSpacing = KubusSpacing.lg,
    this.statusLineSpacing = KubusSpacing.sm,
  });

  final Widget drawing;
  final List<ArLoadingStatusLine> statusLines;
  final double drawingStatusSpacing;
  final double statusLineSpacing;

  static const scrollKey = ValueKey<String>('ar-loading-scroll');

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, body) {
        final bodyHeight = body.maxHeight;
        final width = body.maxWidth;
        final textScaler = MediaQuery.textScalerOf(context);
        final defaultStyle = DefaultTextStyle.of(context).style;
        final statusHeight = _statusHeight(
          context,
          width: width,
          textScaler: textScaler,
          defaultStyle: defaultStyle,
        );
        final status = _buildStatus(defaultStyle);

        if (!bodyHeight.isFinite) {
          return Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              drawing,
              SizedBox(height: drawingStatusSpacing),
              status,
            ],
          );
        }

        if (statusHeight > bodyHeight) {
          return SingleChildScrollView(
            key: scrollKey,
            child: SizedBox(width: width, child: status),
          );
        }

        final remainingHeight = bodyHeight - statusHeight;
        final visibleGap = remainingHeight < drawingStatusSpacing
            ? remainingHeight
            : drawingStatusSpacing;
        return Column(
          children: [
            SizedBox(
              width: width,
              height: remainingHeight - visibleGap,
              child: drawing,
            ),
            SizedBox(height: visibleGap),
            status,
          ],
        );
      },
    );
  }

  Widget _buildStatus(TextStyle defaultStyle) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (var index = 0; index < statusLines.length; index++) ...[
          if (index > 0) SizedBox(height: statusLineSpacing),
          Text(
            statusLines[index].text,
            textAlign: statusLines[index].textAlign,
            style: defaultStyle.merge(statusLines[index].style),
          ),
        ],
      ],
    );
  }

  double _statusHeight(
    BuildContext context, {
    required double width,
    required TextScaler textScaler,
    required TextStyle defaultStyle,
  }) {
    var height = 0.0;
    for (var index = 0; index < statusLines.length; index++) {
      if (index > 0) height += statusLineSpacing;
      final line = statusLines[index];
      final painter = TextPainter(
        text: TextSpan(
          text: line.text,
          style: defaultStyle.merge(line.style),
        ),
        textAlign: line.textAlign,
        textDirection: Directionality.of(context),
        textScaler: textScaler,
        locale: Localizations.maybeLocaleOf(context),
      )..layout(maxWidth: width);
      height += painter.height;
      painter.dispose();
    }
    return height;
  }
}

/// Loading artwork and status copy for the bounded AR body.
class ArLoadingOverlay extends StatelessWidget {
  const ArLoadingOverlay({super.key, required this.isARReady});

  final bool isARReady;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final colors = KubusFamilyColors.of(context);
    final type = KubusFamilyType.of(context);
    return ArLoadingLayout(
      drawing: const AppLoading(),
      statusLines: [
        ArLoadingStatusLine(
          text: l10n.arInitializingTitle,
          style: type.heading.copyWith(
            color: colors.ink,
            fontSize: 21,
            height: 1,
            fontWeight: FontWeight.w800,
          ),
        ),
        ArLoadingStatusLine(
          text: isARReady ? l10n.arReadyStatus : l10n.arSettingUpStatus,
          style: type.body.copyWith(
            color: colors.ink,
            fontSize: 17,
            height: 1,
          ),
        ),
      ],
      statusLineSpacing: 2,
    );
  }
}
