import 'package:flutter/material.dart';
import 'package:art_kubus/l10n/app_localizations.dart';
import 'package:art_kubus/core/place_navigation.dart';
import 'package:art_kubus/utils/kubus_family_tokens.dart';
import 'package:art_kubus/widgets/common/kubus_square_title.dart';
import 'package:art_kubus/widgets/kubus_button.dart';
import 'package:art_kubus/widgets/navigation/kubus_place.dart';

/// Where a payment page returns to. The address it is opened with proves
/// nothing about the payment, so the page only leads back into the app.
class PromotionCheckoutReturnScreen extends StatelessWidget {
  const PromotionCheckoutReturnScreen({super.key});

  Future<void> _openHome(BuildContext context) async {
    final route = ModalRoute.of(context);
    final navigator = route?.navigator;
    await openKubusPlace(context, KubusPlace.home);
    if (!context.mounted ||
        route == null ||
        !route.isActive ||
        !route.isCurrent ||
        !(navigator?.canPop() ?? false)) {
      return;
    }
    await navigator!.maybePop();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final colors = KubusFamilyColors.of(context);
    final grid = KubusGrid.of(context);
    final type = KubusFamilyType.of(context);

    return Scaffold(
      backgroundColor: colors.ground,
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: EdgeInsets.all(grid.gutter),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 610),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  KubusSquareTitle(
                    title: l10n.promotionCheckoutReturnAppBarTitle,
                    contentGap: KubusSpace.s55,
                  ),
                  Text(
                    l10n.promotionCheckoutReturnDefaultBody,
                    style: type.body,
                  ),
                  const SizedBox(height: KubusSpace.s34),
                  KubusButton(
                    label: l10n.promotionCheckoutOpenAppButton,
                    isFullWidth: grid.isPhone,
                    backgroundColor: colors.ink,
                    foregroundColor: colors.ground,
                    onPressed: () => _openHome(context),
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
