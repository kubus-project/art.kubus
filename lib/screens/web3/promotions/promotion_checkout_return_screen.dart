import 'package:flutter/material.dart';
import 'package:art_kubus/l10n/app_localizations.dart';
import 'package:art_kubus/utils/kubus_color_roles.dart';
import 'package:art_kubus/utils/kubus_family_tokens.dart';
import 'package:art_kubus/widgets/kubus_button.dart';
import 'package:art_kubus/widgets/promotion/promotion_parts.dart';

class PromotionCheckoutReturnScreen extends StatelessWidget {
  const PromotionCheckoutReturnScreen({
    super.key,
    this.status,
    this.sessionId,
  });

  final String? status;
  final String? sessionId;

  bool get _isSuccess => (status ?? '').trim().toLowerCase() == 'success';
  bool get _isCancelled => (status ?? '').trim().toLowerCase() == 'cancelled';

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final title = _isSuccess
        ? l10n.promotionCheckoutReturnSuccessTitle
        : _isCancelled
            ? l10n.promotionCheckoutReturnCancelledTitle
            : l10n.promotionCheckoutReturnDefaultTitle;
    final body = _isSuccess
        ? l10n.promotionCheckoutReturnSuccessBody
        : _isCancelled
            ? l10n.promotionCheckoutReturnCancelledBody
            : l10n.promotionCheckoutReturnDefaultBody;
    final colors = KubusFamilyColors.of(context);
    final grid = KubusGrid.of(context);
    // Ink for a payment received, the error colour for none, an open square
    // while the answer is not known. The title says it in words.
    final tone = _isCancelled ? KubusColorRoles.of(context).error : colors.ink;
    final session = (sessionId ?? '').trim();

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
                  PromotionSquare(
                    filled: _isSuccess || _isCancelled,
                    color: tone,
                  ),
                  const SizedBox(height: KubusSpace.s21),
                  Semantics(
                    header: true,
                    child: Text(
                      title,
                      style: promotionText(context, 24, FontWeight.w800),
                    ),
                  ),
                  const SizedBox(height: KubusSpace.s13),
                  Text(
                    body,
                    style: promotionText(context, 17, FontWeight.w500),
                  ),
                  if (session.isNotEmpty) ...[
                    const SizedBox(height: KubusSpace.s13),
                    SelectableText(
                      l10n.promotionCheckoutReturnSessionLabel(session),
                      style: promotionText(context, 15, FontWeight.w500,
                          muted: true),
                    ),
                  ],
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
