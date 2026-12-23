import 'package:flutter/material.dart';
import 'package:art_kubus/l10n/app_localizations.dart';
import 'package:art_kubus/utils/kubus_color_roles.dart';

import '../../models/promotion.dart';
import '../../utils/kubus_family_tokens.dart';
import 'promotion_parts.dart';

/// A visual grid showing slot availability for premium tier promotions
class SlotAvailabilityGrid extends StatelessWidget {
  const SlotAvailabilityGrid({
    super.key,
    required this.availability,
    required this.selectedSlot,
    required this.onSlotSelected,
    this.alternatives,
    this.onAlternativeSelected,
  });

  final SlotAvailability availability;
  final int? selectedSlot;
  final ValueChanged<int> onSlotSelected;
  final AlternativeDatesResponse? alternatives;
  final ValueChanged<AlternativeDate>? onAlternativeSelected;

  String _bookedUntil(BuildContext context, List<SlotBooking> bookings) {
    if (bookings.isEmpty) return '';
    return MaterialLocalizations.of(context)
        .formatMediumDate(bookings.first.endsAt);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;

    if (!availability.isSlotBased || availability.slots == null) {
      return const SizedBox.shrink();
    }

    final slots = availability.slots!;
    final hasUnavailableSelected = selectedSlot != null &&
        slots.any((s) => s.slotIndex == selectedSlot && !s.isAvailable);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          l10n.promotionBuilderSelectSlotTitle,
          style: promotionText(context, 17, FontWeight.w800),
        ),
        Text(
          l10n.promotionBuilderPremiumSlotsHint,
          style: promotionText(context, 15, FontWeight.w500, muted: true),
        ),
        const SizedBox(height: KubusSpace.s13),
        Wrap(
          spacing: KubusSpace.s8,
          runSpacing: KubusSpace.s8,
          children: [
            for (final slot in slots)
              PromotionChoice(
                selected: selectedSlot == slot.slotIndex,
                onTap: () => onSlotSelected(slot.slotIndex),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(l10n.promotionBuilderSlotLabel(slot.slotIndex)),
                    // A taken slot says so in words.
                    Text(
                      slot.isAvailable
                          ? l10n.promotionBuilderSlotAvailable
                          : l10n.promotionBuilderSlotBookedUntil(
                              _bookedUntil(context, slot.bookings),
                            ),
                    ),
                  ],
                ),
              ),
          ],
        ),
        if (hasUnavailableSelected && alternatives != null) ...[
          const SizedBox(height: KubusSpace.s21),
          _AlternativeDatesSection(
            alternatives: alternatives!,
            onSelected: onAlternativeSelected,
          ),
        ],
      ],
    );
  }
}

class _AlternativeDatesSection extends StatelessWidget {
  const _AlternativeDatesSection({
    required this.alternatives,
    this.onSelected,
  });

  final AlternativeDatesResponse alternatives;
  final ValueChanged<AlternativeDate>? onSelected;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;

    if (alternatives.alternatives.isEmpty) {
      return PromotionNotice(
        message: l10n.promotionBuilderNoAlternativeDates,
        tone: KubusColorRoles.of(context).error,
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          l10n.promotionBuilderAlternativeDates,
          style: promotionText(context, 17, FontWeight.w800),
        ),
        const SizedBox(height: KubusSpace.s8),
        Wrap(
          spacing: KubusSpace.s8,
          runSpacing: KubusSpace.s8,
          children: [
            for (final alternative in alternatives.alternatives)
              PromotionChoice(
                selected: false,
                onTap:
                    onSelected == null ? null : () => onSelected!(alternative),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(_formatDate(context, alternative.startDate)),
                    Text(
                      alternative.daysUntilStart == 0
                          ? l10n.promotionBuilderStartImmediately
                          : l10n.promotionBuilderDurationDays(
                              alternative.daysUntilStart,
                            ),
                    ),
                  ],
                ),
              ),
          ],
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
