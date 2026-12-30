import 'package:flutter/material.dart';
import 'package:art_kubus/l10n/app_localizations.dart';
import 'package:art_kubus/utils/kubus_family_tokens.dart';
import 'package:art_kubus/widgets/kubus_button.dart';
import 'package:art_kubus/widgets/promotion/promotion_parts.dart';

/// Where a payment page returns to. The address it is opened with proves
/// nothing about the payment, so the page only leads back into the app.
class PromotionCheckoutReturnScreen extends StatelessWidget {
  const PromotionCheckoutReturnScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final colors = KubusFamilyColors.of(context);
    final grid = KubusGrid.of(context);

    void open(String route) =>
        Navigator.of(context).pushNamedAndRemoveUntil(route, (route) => false);

    return Scaffold(
      backgroundColor: colors.ground,
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: EdgeInsets.all(grid.gutter),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 440),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  PromotionSquare(filled: false, color: colors.ink),
                  const SizedBox(height: KubusSpace.s21),
                  Semantics(
                    header: true,
                    child: Text(
                      l10n.promotionCheckoutReturnDefaultTitle,
                      style: promotionText(context, 24, FontWeight.w800),
                    ),
                  ),
                  const SizedBox(height: KubusSpace.s13),
                  Text(
                    l10n.promotionCheckoutReturnDefaultBody,
                    style: promotionText(context, 17, FontWeight.w500),
                  ),
                  const SizedBox(height: KubusSpace.s34),
                  KubusButton(
                    label: l10n.promotionCheckoutOpenAppButton,
                    isFullWidth: true,
                    backgroundColor: colors.ink,
                    foregroundColor: colors.ground,
                    onPressed: () => open('/main'),
                  ),
                  const SizedBox(height: KubusSpace.s8),
                  KubusButton(
                    label: l10n.commonSignIn,
                    isFullWidth: true,
                    variant: KubusButtonVariant.quiet,
                    onPressed: () => open('/sign-in'),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
