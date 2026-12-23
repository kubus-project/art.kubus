import 'package:flutter/material.dart';
import 'package:art_kubus/l10n/app_localizations.dart';

import '../../models/promotion.dart';
import '../../utils/kubus_color_roles.dart';
import '../../utils/kubus_family_tokens.dart';
import 'promotion_parts.dart';

/// A card showing the price breakdown for a promotion quote
class PriceSummaryCard extends StatelessWidget {
  const PriceSummaryCard({
    super.key,
    required this.quote,
    required this.selectedPaymentMethod,
    required this.onPaymentMethodChanged,
    this.kub8Balance = 0,
    this.hasEnoughKub8,
    this.kub8AvailableText,
  });

  final PriceQuote quote;
  final PromotionPaymentMethod selectedPaymentMethod;
  final ValueChanged<PromotionPaymentMethod> onPaymentMethodChanged;
  final double kub8Balance;

  /// Eligibility decided on raw units against the quote (the same check
  /// that gates submission). When null, falls back to [kub8Balance].
  final bool? hasEnoughKub8;

  /// Available balance derived from the same raw units, truncated.
  final String? kub8AvailableText;

  @override
  Widget build(BuildContext context) {
    final roles = KubusColorRoles.of(context);
    final l10n = AppLocalizations.of(context)!;

    final pricing = quote.pricing;
    final isFiat = selectedPaymentMethod == PromotionPaymentMethod.fiatCard;

    final basePrice = isFiat ? pricing.baseFiatPrice : pricing.baseKub8Price;
    final finalPrice = isFiat ? pricing.finalFiatPrice : pricing.finalKub8Price;
    // For KUB8 the charged amount is the quote's exact amount.
    final kub8Charged = quote.kub8?.amount;
    final pricePerDay =
        isFiat ? pricing.fiatPricePerDay : pricing.kub8PricePerDay;
    final currencySymbol = isFiat ? '€' : '';
    final currencySuffix = isFiat ? '' : ' KUB8';

    final hasDiscount = pricing.discountPercent > 0;
    final insufficientKub8 = !isFiat &&
        (hasEnoughKub8 != null
            ? !hasEnoughKub8!
            : kub8Balance < pricing.finalKub8Price);
    final perDayLabel = l10n.promotionBuilderPerDay(
      '$currencySymbol${pricePerDay.toStringAsFixed(2)}$currencySuffix',
    );

    final muted = promotionText(context, 15, FontWeight.w500, muted: true);
    final total = !isFiat && kub8Charged != null
        ? '$kub8Charged$currencySuffix'
        : '$currencySymbol${finalPrice.toStringAsFixed(2)}$currencySuffix';

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // Payment method: one of two. KUB8 only when the quote allows it.
        Wrap(
          spacing: KubusSpace.s8,
          runSpacing: KubusSpace.s8,
          children: [
            PromotionChoice(
              selected: isFiat,
              onTap: () =>
                  onPaymentMethodChanged(PromotionPaymentMethod.fiatCard),
              child: Text(l10n.promotionBuilderPaymentFiat),
            ),
            PromotionChoice(
              selected: !isFiat,
              onTap: quote.supportsKub8
                  ? () => onPaymentMethodChanged(PromotionPaymentMethod.kub8Spl)
                  : null,
              child: Text(l10n.promotionBuilderPaymentKub8),
            ),
          ],
        ),
        const SizedBox(height: KubusSpace.s21),
        _PriceRow(
          label:
              '${l10n.promotionBuilderDurationDays(quote.durationDays)} × $perDayLabel',
          value:
              '$currencySymbol${basePrice.toStringAsFixed(2)}$currencySuffix',
        ),
        if (hasDiscount)
          _PriceRow(
            label:
                '${l10n.promotionBuilderPriceDiscount} (${pricing.discountPercent.toStringAsFixed(0)}%)',
            value:
                '-$currencySymbol${(basePrice - finalPrice).toStringAsFixed(2)}$currencySuffix',
          ),
        const SizedBox(height: KubusSpace.s13),
        MergeSemantics(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Expanded(
                child: Text(
                  l10n.promotionBuilderPriceTotal,
                  style: promotionText(context, 17, FontWeight.w800),
                ),
              ),
              Text(total, style: promotionText(context, 24, FontWeight.w800)),
            ],
          ),
        ),
        if (insufficientKub8) ...[
          const SizedBox(height: KubusSpace.s21),
          PromotionNotice(
            message: l10n.promotionBuilderInsufficientKub8Balance(
              kub8AvailableText ?? kub8Balance.toStringAsFixed(2),
            ),
            tone: roles.error,
          ),
        ],
        const SizedBox(height: KubusSpace.s21),
        Text(
          '${_formatDate(context, quote.schedule.startDate)} → ${_formatDate(context, quote.schedule.endDate)}',
          style: muted,
        ),
        Text(
          quote.isRefundable
              ? l10n.promotionBuilderCancellationNote
              : l10n.promotionBuilderNoRefundNote,
          style: muted,
        ),
      ],
    );
  }

  String _formatDate(BuildContext context, String dateStr) {
    try {
      final date = DateTime.parse(dateStr);
      return MaterialLocalizations.of(context).formatMediumDate(date);
    } catch (_) {
      return dateStr;
    }
  }
}

class _PriceRow extends StatelessWidget {
  const _PriceRow({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) => MergeSemantics(
        child: Padding(
          padding: const EdgeInsets.only(bottom: KubusSpace.s8),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Text(
                  label,
                  style:
                      promotionText(context, 15, FontWeight.w500, muted: true),
                ),
              ),
              const SizedBox(width: KubusSpace.s13),
              Text(value, style: promotionText(context, 15, FontWeight.w700)),
            ],
          ),
        ),
      );
}
