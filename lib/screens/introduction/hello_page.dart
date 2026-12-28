import 'package:flutter/material.dart';

import '../../utils/kubus_family_tokens.dart';
import '../../widgets/achievement/badge_drawing.dart';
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
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Text(
            headline,
            style: type.numeral.copyWith(height: 38 / 34),
          ),
          const SizedBox(height: KubusSpace.s21),
          for (final benefit in benefits) ...<Widget>[
            _IntroductionBenefitRow(benefit: benefit),
            if (benefit != benefits.last)
              const SizedBox(height: KubusSpace.s13),
          ],
          const SizedBox(height: KubusSpace.s21),
          KubusButton(
            form: true,
            isFullWidth: true,
            label: makeAccountLabel,
            onPressed: onMakeAccount,
          ),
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

  Widget _desktopContent(BuildContext context) => LayoutBuilder(
        // The column sizes the page: a link outside a fixed height is painted
        // but cannot be pressed.
        builder: (context, constraints) => ConstrainedBox(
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
                  width: 420,
                  child: _desktopContentColumn(context),
                ),
              ),
              Positioned(
                left: 460,
                top: 210,
                child: IntroductionModelMap(
                  models: desktopModels,
                  paintedModelIds: {
                    for (final model in desktopModels) model.id,
                  },
                  unit: 29,
                ),
              ),
            ],
          ),
        ),
      );

  Widget _desktopContentColumn(BuildContext context) {
    final type = KubusFamilyType.of(context);
    final colors = KubusFamilyColors.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        Text(headline, style: type.numeralLarge),
        const SizedBox(height: KubusSpace.s34),
        for (final benefit in benefits) _DesktopBenefitRow(benefit: benefit),
        const SizedBox(height: KubusSpace.s21),
        KubusButton(
          form: true,
          isFullWidth: true,
          label: makeAccountLabel,
          onPressed: onMakeAccount,
        ),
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
  Widget build(BuildContext context) => SizedBox(
        height: 76,
        child: Stack(
          clipBehavior: Clip.none,
          children: <Widget>[
            Positioned(
              left: 0,
              top: 0,
              width: 68,
              height: 68,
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
            Positioned(
              left: 89,
              top: 13,
              right: 0,
              child: Text(
                benefit.label,
                style: KubusFamilyType.of(context).body,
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
