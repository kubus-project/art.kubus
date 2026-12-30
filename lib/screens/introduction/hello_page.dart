import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../utils/kubus_family_tokens.dart';
import '../../widgets/achievement/badge_drawing.dart';
import '../../widgets/common/kubus_offset_block.dart';
import '../../widgets/common/kubus_whole_words.dart';
import '../../widgets/kubus_button.dart';
import 'introduction_frame.dart';

@immutable
class IntroductionBenefit {
  const IntroductionBenefit({
    required this.label,
    required this.modelCode,
    required this.category,
  });

  final String label;
  final String modelCode;
  final String category;
}

/// First-visit welcome. It describes the open map and returns each choice to
/// the flow owner without owning navigation or account state.
class HelloPage extends StatelessWidget {
  const HelloPage({
    super.key,
    required this.title,
    required this.headline,
    required this.benefits,
    required this.makeAccountLabel,
    required this.existingAccountLabel,
    required this.lookAroundLabel,
    required this.accountClosureLabel,
    required this.onMakeAccount,
    required this.onExistingAccount,
    required this.onLookAround,
    required this.onAccountClosure,
    required this.desktopModels,
    this.onBack,
  }) : assert(desktopModels.length == 3);

  final String title;
  final String headline;
  final List<IntroductionBenefit> benefits;
  final String makeAccountLabel;
  final String existingAccountLabel;
  final String lookAroundLabel;
  final String accountClosureLabel;
  final VoidCallback onMakeAccount;
  final VoidCallback onExistingAccount;
  final VoidCallback onLookAround;
  final VoidCallback onAccountClosure;
  final List<IntroductionMapModel> desktopModels;
  final VoidCallback? onBack;

  @override
  Widget build(BuildContext context) {
    final type = KubusFamilyType.of(context);
    final colors = KubusFamilyColors.of(context);
    return IntroductionFrame(
      title: title,
      desktopChild: _desktopContent(context),
      onBack: onBack,
      // The word stands as high as drawn, so that the button is on the first
      // screen; a short phone gives up more of the air above it.
      phoneHeadTop: (window) => window.height < 700 ? 13 : 58,
      centredFrom: 900,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          LayoutBuilder(builder: (context, constraints) {
            final drawn = type.numeral.copyWith(height: 38 / 34);
            // One thought per line where the column holds each of them.
            final lines = _thoughtLines(headline);
            return Text(
              _linesFit(context, lines, drawn, constraints.maxWidth)
                  ? lines
                  : headline,
              style: kubusWholeWordsStyle(
                context,
                headline,
                drawn,
                constraints.maxWidth,
              ),
            );
          }),
          const SizedBox(height: KubusSpace.s21),
          for (final benefit in benefits) ...<Widget>[
            _IntroductionBenefitRow(benefit: benefit),
            if (benefit != benefits.last)
              const SizedBox(height: KubusSpace.s13),
          ],
          const SizedBox(height: KubusSpace.s21),
          _makeAccountButton(),
          const SizedBox(height: KubusSpace.s13),
          _HelloTextLink(
            label: existingAccountLabel,
            onPressed: onExistingAccount,
          ),
          _HelloTextLink(
            label: lookAroundLabel,
            onPressed: onLookAround,
          ),
          const SizedBox(height: KubusSpace.s8),
          TextButton(
            onPressed: onAccountClosure,
            style: TextButton.styleFrom(
              padding: EdgeInsets.zero,
              minimumSize: const Size(44, 44),
              alignment: AlignmentDirectional.centerStart,
              tapTargetSize: MaterialTapTargetSize.shrinkWrap,
            ),
            child: Text(
              accountClosureLabel,
              style: type.small.copyWith(
                color: colors.active,
                decoration: TextDecoration.underline,
                decorationColor: colors.active,
              ),
            ),
          ),
        ],
      ),
    );
  }

  /// The page's one filled action, on the grey offset block as drawn.
  Widget _makeAccountButton() => KubusOffsetBlock(
        depth: KubusSpace.s8,
        child: KubusButton(
          form: true,
          isFullWidth: true,
          label: makeAccountLabel,
          onPressed: onMakeAccount,
        ),
      );

  /// A line after the first sentence and after the last comma's thought.
  static String _thoughtLines(String text) {
    final first = text.indexOf('. ');
    final last = text.lastIndexOf(', ');
    var comma = last < 0 ? -1 : last;
    // The closing clause is at least three words: in Slovene it has a comma
    // of its own ("dodaj, kar vidiš"), so the break stands one comma earlier.
    if (text.substring(comma + 1).trim().split(' ').length < 3) {
      comma = text.lastIndexOf(', ', comma - 1);
    }
    if (first < 0 || comma <= first) return text;
    return '${text.substring(0, first + 1)}\n'
        '${text.substring(first + 2, comma + 1)}\n'
        '${text.substring(comma + 2)}';
  }

  static bool _linesFit(
      BuildContext context, String lines, TextStyle style, double width) {
    final painter = TextPainter(
      text: TextSpan(text: lines, style: style),
      textScaler: MediaQuery.textScalerOf(context),
      textDirection: Directionality.of(context),
    )..layout();
    final fits = painter.width <= width - 1;
    painter.dispose();
    return fits;
  }

  static const double _desktopCopyWidth = 420;

  Widget _desktopContent(BuildContext context) => LayoutBuilder(
        // The column sizes the page: a link outside a fixed height is painted
        // but cannot be pressed.
        builder: (context, constraints) {
          // Drawn for 900 px beside the word. In less the map is smaller and
          // stays level with the words; too small to read, it is left out.
          const mapX = 460.0;
          final scale =
              math.min(1.0, (constraints.maxWidth - mapX) / (900 - mapX));
          final unit = 29 * scale;
          const tiles = IntroductionMapGround.tileCount + 2;
          return ConstrainedBox(
            constraints: BoxConstraints(
              minWidth: constraints.maxWidth,
              minHeight: 800,
            ),
            child: Stack(
              clipBehavior: Clip.none,
              children: <Widget>[
                Padding(
                  padding: const EdgeInsets.only(top: 104),
                  child: SizedBox(
                    width: _desktopCopyWidth,
                    child: _desktopContentColumn(context),
                  ),
                ),
                if (scale > .45)
                  Positioned(
                    left: mapX,
                    top: 210 + (29 - unit) * tiles / 2,
                    child: IntroductionModelMap(
                      models: desktopModels,
                      paintedModelIds: {
                        for (final model in desktopModels) model.id,
                      },
                      unit: unit,
                    ),
                  ),
              ],
            ),
          );
        },
      );

  Widget _desktopContentColumn(BuildContext context) {
    final type = KubusFamilyType.of(context);
    final colors = KubusFamilyColors.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        Text(
          headline,
          style: kubusWholeWordsStyle(
              context, headline, type.numeralLarge, _desktopCopyWidth),
        ),
        const SizedBox(height: KubusSpace.s34),
        for (final benefit in benefits) _DesktopBenefitRow(benefit: benefit),
        const SizedBox(height: KubusSpace.s21),
        _makeAccountButton(),
        const SizedBox(height: KubusSpace.s21),
        Row(
          children: <Widget>[
            Expanded(
              child: _HelloTextLink(
                label: existingAccountLabel,
                onPressed: onExistingAccount,
              ),
            ),
            Expanded(
              child: _HelloTextLink(
                label: lookAroundLabel,
                onPressed: onLookAround,
              ),
            ),
          ],
        ),
        const SizedBox(height: KubusSpace.s8),
        TextButton(
          onPressed: onAccountClosure,
          style: TextButton.styleFrom(
            padding: EdgeInsets.zero,
            minimumSize: const Size(44, 44),
            alignment: AlignmentDirectional.centerStart,
            tapTargetSize: MaterialTapTargetSize.shrinkWrap,
          ),
          child: Text(
            accountClosureLabel,
            style: type.small.copyWith(
              color: colors.active,
              decoration: TextDecoration.underline,
              decorationColor: colors.active,
            ),
          ),
        ),
      ],
    );
  }
}

class _IntroductionBenefitRow extends StatelessWidget {
  const _IntroductionBenefitRow({required this.benefit});

  final IntroductionBenefit benefit;

  @override
  Widget build(BuildContext context) {
    final type = KubusFamilyType.of(context);
    return Row(
      crossAxisAlignment: CrossAxisAlignment.center,
      children: <Widget>[
        SizedBox(
          width: KubusSpace.s55,
          height: KubusSpace.s55,
          child: Center(
            child: BadgeDrawing(
              code: benefit.modelCode,
              category: benefit.category,
              steps: 1,
              unit: 9,
              earned: true,
            ),
          ),
        ),
        const SizedBox(width: KubusSpace.s13),
        Expanded(child: Text(benefit.label, style: type.body)),
      ],
    );
  }
}

class _DesktopBenefitRow extends StatelessWidget {
  const _DesktopBenefitRow({required this.benefit});

  final IntroductionBenefit benefit;

  @override
  Widget build(BuildContext context) => ConstrainedBox(
        // Longer words push the next row down.
        constraints: const BoxConstraints(minHeight: 76),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            SizedBox.square(
              dimension: 68,
              child: Align(
                alignment: Alignment.bottomCenter,
                child: BadgeDrawing(
                  code: benefit.modelCode,
                  category: benefit.category,
                  steps: 1,
                  unit: 13,
                  earned: true,
                ),
              ),
            ),
            const SizedBox(width: KubusSpace.s21),
            Expanded(
              child: Padding(
                padding: const EdgeInsets.only(top: KubusSpace.s13),
                child: Text(
                  benefit.label,
                  style: KubusFamilyType.of(context).body,
                ),
              ),
            ),
          ],
        ),
      );
}

class _HelloTextLink extends StatelessWidget {
  const _HelloTextLink({required this.label, required this.onPressed});

  final String label;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) => TextButton(
        onPressed: onPressed,
        style: TextButton.styleFrom(
          padding: EdgeInsets.zero,
          minimumSize: const Size(44, 44),
          alignment: AlignmentDirectional.centerStart,
          tapTargetSize: MaterialTapTargetSize.shrinkWrap,
        ),
        child: Text(
          label,
          style: KubusFamilyType.of(context).link.copyWith(
                decoration: TextDecoration.underline,
                decorationColor: KubusFamilyColors.of(context).active,
              ),
        ),
      );
}
