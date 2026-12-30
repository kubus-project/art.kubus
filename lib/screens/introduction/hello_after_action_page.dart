import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../utils/kubus_family_tokens.dart';
import '../../widgets/common/kubus_whole_words.dart';
import 'introduction_frame.dart';

/// Welcome shown after a protected action has been carried out or is waiting
/// for e-mail confirmation. Its copy and picture are supplied by the caller.
class HelloAfterActionPage extends StatelessWidget {
  const HelloAfterActionPage({
    super.key,
    required this.title,
    required this.completedHeadline,
    required this.completedDetail,
    required this.waitingHeadline,
    required this.waitingDetail,
    required this.waiting,
    required this.subjectLabel,
    required this.subjectPicture,
    required this.continueLabel,
    required this.actionFailureFallback,
    required this.onContinue,
    this.failureSentence,
    this.stepIndex,
    this.stepCount,
    this.stepAnnouncement,
    this.onBack,
  });

  final String title;
  final String completedHeadline;
  final String completedDetail;
  final String waitingHeadline;
  final String waitingDetail;
  final String? failureSentence;
  final bool waiting;
  final String subjectLabel;
  final Widget subjectPicture;
  final String continueLabel;
  final String actionFailureFallback;
  final IntroductionAsyncCallback onContinue;
  final int? stepIndex;
  final int? stepCount;
  final String? stepAnnouncement;
  final VoidCallback? onBack;

  @override
  Widget build(BuildContext context) {
    final type = KubusFamilyType.of(context);
    final line =
        failureSentence ?? (waiting ? waitingHeadline : completedHeadline);
    final detail = failureSentence == null
        ? waiting
            ? waitingDetail
            : completedDetail
        : null;

    return IntroductionFrame(
      title: title,
      desktopChild: _desktopContent(context, line, detail),
      stepIndex: stepIndex,
      stepCount: stepCount,
      stepAnnouncement: stepAnnouncement,
      onBack: onBack,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          LayoutBuilder(
            builder: (context, constraints) => Text(
              line,
              style: failureSentence == null
                  ? kubusWholeWordsStyle(
                      context,
                      line,
                      type.numeral.copyWith(height: 38 / 34),
                      constraints.maxWidth,
                    )
                  : type.body,
            ),
          ),
          if (detail != null) ...<Widget>[
            const SizedBox(height: KubusSpace.s13),
            Text(detail, style: type.body),
          ],
          const SizedBox(height: KubusSpace.s13),
          LayoutBuilder(
            builder: (context, constraints) => Center(
              child: _map(
                context,
                math.min(
                  20.0,
                  constraints.maxWidth /
                      (2 *
                          IntroductionMapGround.tileCount *
                          0.8660254037844386),
                ),
              ),
            ),
          ),
          const SizedBox(height: KubusSpace.s34),
          IntroductionAsyncButton(
            key: const Key('introduction-hello-action-continue'),
            label: continueLabel,
            failureFallback: actionFailureFallback,
            onPressed: onContinue,
          ),
        ],
      ),
    );
  }

  static const double _desktopCopyWidth = 400;

  Widget _desktopContent(BuildContext context, String line, String? detail) =>
      LayoutBuilder(
        builder: (context, constraints) {
          // Drawn for 900 px beside the word. In less the map is smaller, so
          // its cube stands right of the copy, and moves down, so its upper
          // edge keeps its distance from the button.
          final unit = math.min(
              44.0,
              (constraints.maxWidth - _desktopCopyWidth - KubusSpace.s21) /
                  (6 * math.sqrt(3)));
          final mapWidth =
              IntroductionMapGround.tileCount * math.sqrt(3) * unit;
          final mapHeight = (IntroductionMapGround.tileCount + 2) * unit;
          final peak = constraints.maxWidth - mapWidth / 2;
          double edgeAt(double unit, double peak) =>
              2 * unit + math.max(0.0, peak - _desktopCopyWidth) / math.sqrt(3);
          final edge = edgeAt(unit, peak);
          // The map stands on the page's lower edge. Longer words push it
          // down, so nothing of it is ever over the button.
          return ConstrainedBox(
            constraints: BoxConstraints(
              minWidth: constraints.maxWidth,
              minHeight: 276 + edgeAt(44, 557) - edge + mapHeight,
            ),
            child: Stack(
              clipBehavior: Clip.none,
              children: <Widget>[
                Positioned(
                  right: 0,
                  bottom: 0,
                  child: IgnorePointer(child: _map(context, unit)),
                ),
                Padding(
                  padding: EdgeInsets.only(
                      top: 104, bottom: mapHeight - edge + KubusSpace.s21),
                  child: SizedBox(
                    width: _desktopCopyWidth,
                    child: _copyAndContinue(context, line, detail),
                  ),
                ),
              ],
            ),
          );
        },
      );

  Widget _map(BuildContext context, double unit) {
    final width =
        2 * IntroductionMapGround.tileCount * 0.8660254037844386 * unit;
    final edge = 4 * unit;
    final cubeWidth = math.sqrt(3) * edge;
    final base = IntroductionMapGround.point(7, 6, unit);
    return Semantics(
      image: true,
      label: subjectLabel,
      child: ExcludeSemantics(
        child: IntroductionMapGround(
          unit: unit,
          child: SizedBox(
            width: width,
            height: (IntroductionMapGround.tileCount + 2) * unit,
            child: Stack(
              clipBehavior: Clip.none,
              children: <Widget>[
                if (!waiting)
                  Positioned.fill(
                    child: CustomPaint(
                      painter: IntroductionWorkGroundShadow(
                        unit: unit,
                        color: KubusFamilyColors.of(context).offset,
                      ),
                    ),
                  ),
                Positioned(
                  left: width / 2 + base.dx - cubeWidth / 2,
                  top: 2 * unit + base.dy - 2 * edge,
                  child: IntroductionWorkCube(
                    unit: unit,
                    picture: subjectPicture,
                    waiting: waiting,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _copyAndContinue(BuildContext context, String line, String? detail) =>
      Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Text(
            line,
            style: detail == null
                ? KubusFamilyType.of(context).body
                : kubusWholeWordsStyle(
                    context,
                    line,
                    KubusFamilyType.of(context).numeralLarge,
                    _desktopCopyWidth),
          ),
          if (detail != null) ...<Widget>[
            const SizedBox(height: KubusSpace.s21),
            Text(
              detail,
              style: KubusFamilyType.of(context).lede.copyWith(height: 28 / 21),
            ),
          ],
          const SizedBox(height: KubusSpace.s34),
          IntroductionAsyncButton(
            key: const Key('introduction-hello-action-continue'),
            label: continueLabel,
            failureFallback: actionFailureFallback,
            onPressed: onContinue,
          ),
        ],
      );
}
