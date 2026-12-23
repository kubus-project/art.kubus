import 'dart:async';

import 'package:flutter/material.dart';
import '../inline_loading.dart';
import 'package:art_kubus/l10n/app_localizations.dart';
import 'package:provider/provider.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../config/api_keys.dart';
import '../../models/promotion.dart';
import '../../providers/promotion_provider.dart';
import '../../providers/wallet_provider.dart';
import '../../utils/design_tokens.dart';
import '../../utils/kubus_color_roles.dart';
import '../glass_components.dart';
import '../../utils/support_links.dart';
import 'duration_slider.dart';
import 'price_summary_card.dart';
import 'slot_availability_grid.dart';
import 'tier_selection_card.dart';
import '../../utils/token_amount_display.dart';
import '../common/kubus_flat_panel.dart';
import '../dashboard/kubus_dashboard_chrome.dart';
import '../states/kubus_product_states.dart';

/// Shows the dynamic promotion builder sheet
Future<void> showPromotionBuilderSheet({
  required BuildContext context,
  required PromotionEntityType entityType,
  required String entityId,
  required String entityLabel,
  void Function(Route<dynamic>?)? onRouteOpened,
}) async {
  final provider = context.read<PromotionProvider>();
  await provider.loadRateCards(entityType);
  await provider.loadMyRequests(force: true);
  if (!context.mounted) return;

  await showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    showDragHandle: false,
    useSafeArea: true,
    backgroundColor: Colors.transparent,
    builder: (sheetContext) {
      onRouteOpened?.call(ModalRoute.of(sheetContext));
      final height = MediaQuery.of(sheetContext).size.height * 0.86;
      return Padding(
        padding: const EdgeInsets.symmetric(horizontal: KubusSpacing.sm),
        // Opaque flat sheet: a translucent glass tint over the modal
        // barrier read as muddy grey and dropped text contrast.
        child: DecoratedBox(
          decoration: BoxDecoration(
            color: KubusColorRoles.of(sheetContext).ground,
            borderRadius: const BorderRadius.vertical(
              top: Radius.circular(KubusRadius.xl),
            ),
            border: Border.all(color: KubusColorRoles.of(sheetContext).rule),
          ),
          child: SizedBox(
            height: height,
            child: _PromotionBuilderSheet(
              entityType: entityType,
              entityId: entityId,
              entityLabel: entityLabel,
              onRouteOpened: onRouteOpened,
            ),
          ),
        ),
      );
    },
  );

  // Clean up quote state when sheet closes
  if (context.mounted) {
    context.read<PromotionProvider>().clearQuote();
  }
}

class _PromotionBuilderSheet extends StatefulWidget {
  const _PromotionBuilderSheet({
    required this.entityType,
    required this.entityId,
    required this.entityLabel,
    this.onRouteOpened,
  });

  final PromotionEntityType entityType;
  final String entityId;
  final String entityLabel;

  /// Told of every dialog and sheet opened from here, so that the page can
  /// close them when its account changes.
  final void Function(Route<dynamic>?)? onRouteOpened;

  @override
  State<_PromotionBuilderSheet> createState() => _PromotionBuilderSheetState();
}

class _PromotionBuilderSheetState extends State<_PromotionBuilderSheet> {
  PromotionRateCard? _selectedRateCard;
  int _durationDays = 7;
  int? _selectedSlot;
  DateTime _startDate = DateTime.now();
  PromotionPaymentMethod _paymentMethod = PromotionPaymentMethod.fiatCard;
  PromotionRequestSubmission? _pendingFiatSubmission;

  bool _loadingQuote = false;
  bool _submitting = false;
  String? _error;

  /// Stable across retries of one submit attempt, so a lost response cannot create a second
  /// promotion request. Cleared whenever the selection changes or the attempt completes.
  String? _submitIdempotencyKey;

  /// A KUB8 transfer that is already on chain but not yet verified. While this is set the user
  /// must retry verification, never sign again.
  PromotionRequestSubmission? _pendingKub8Submission;
  String? _pendingKub8Signature;
  int _quoteRequestGeneration = 0;

  @override
  void initState() {
    super.initState();
    // Consume state, do not create it. The global config is warmed by
    // AppBootstrapService and this entity's rate cards are loaded by
    // showPromotionBuilderSheet before the sheet is built, so choosing a
    // default here is a plain read of data that already exists. Loading a
    // provider from a widget would tie that setup to whether this sheet was
    // opened, and repeat it on every widget lifecycle.
    final rateCards =
        context.read<PromotionProvider>().rateCardsFor(widget.entityType);
    if (rateCards.isNotEmpty) {
      _selectedRateCard = rateCards.first;
      if (_selectedRateCard!.isSlotBased) _selectedSlot = 1;
    }
    // The first quote is still deferred: it is a network call that calls
    // setState when it lands.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || _selectedRateCard == null) return;
      _updateQuote();
    });
  }

  /// Called whenever the selection changes. The previous quote no longer describes what the
  /// user is looking at, so it is dropped immediately rather than lingering on screen.
  /// Applies a selection change and returns the refresh it started.
  ///
  /// Returning the future is what lets a caller that needs the new quote wait
  /// for *this* refresh instead of starting a second one: the generation check
  /// in [_updateQuote] would discard the first result, but both would still
  /// have gone to the backend and both would have churned loading state.
  Future<void> _onSelectionChanged(VoidCallback apply) {
    setState(() {
      apply();
      _submitIdempotencyKey = null;
      _pendingFiatSubmission = null;
    });
    context.read<PromotionProvider>().invalidateQuote();
    return _updateQuote();
  }

  Future<void> _updateQuote() async {
    final rateCard = _selectedRateCard;
    if (rateCard == null) return;
    final generation = ++_quoteRequestGeneration;
    final durationDays = _durationDays;
    final startDate = _startDate;
    final selectedSlot = _selectedSlot;

    setState(() {
      _loadingQuote = true;
      _error = null;
    });

    try {
      final provider = context.read<PromotionProvider>();

      // Check slot availability if premium tier. A stale availability response is dropped by
      // the provider, so it can never contradict the current selection.
      if (rateCard.isSlotBased && _selectedSlot != null) {
        final endDate = startDate.add(Duration(days: durationDays));
        await provider.checkSlotAvailability(
          rateCardId: rateCard.id,
          startDate: startDate,
          endDate: endDate,
        );
      }
      if (!mounted || generation != _quoteRequestGeneration) return;

      // Request an immutable quote. Submission references its quoteId, so the price the user
      // accepts is the price that is charged.
      await provider.requestQuote(
        rateCardId: rateCard.id,
        durationDays: durationDays,
        entityType: widget.entityType,
        targetEntityId: widget.entityId,
        slotIndex: rateCard.isSlotBased ? selectedSlot : null,
        startDate: startDate,
      );
    } catch (e) {
      if (mounted && generation == _quoteRequestGeneration) {
        setState(() => _error = _describeSubmitError(e));
      }
    } finally {
      if (mounted && generation == _quoteRequestGeneration) {
        setState(() => _loadingQuote = false);
      }
    }
  }

  Future<void> _loadAlternatives() async {
    final rateCard = _selectedRateCard;
    if (rateCard == null || !rateCard.isSlotBased || _selectedSlot == null) {
      return;
    }

    try {
      final provider = context.read<PromotionProvider>();
      await provider.getAlternativeDates(
        rateCardId: rateCard.id,
        slotIndex: _selectedSlot!,
        startDate: _startDate,
        durationDays: _durationDays,
      );
    } catch (_) {
      // Ignore errors for alternative dates
    }
  }

  /// One key per submit attempt, reused across retries of that attempt.
  String _ensureIdempotencyKey(String quoteId) {
    final existing = _submitIdempotencyKey;
    if (existing != null) return existing;
    final key =
        'promotion:$quoteId:${DateTime.now().microsecondsSinceEpoch.toRadixString(36)}';
    _submitIdempotencyKey = key;
    return key;
  }

  Future<void> _submit() async {
    final l10n = AppLocalizations.of(context)!;
    final rateCard = _selectedRateCard;
    final provider = context.read<PromotionProvider>();
    final walletProvider = context.read<WalletProvider>();
    final quote = provider.currentQuote;

    if (rateCard == null || quote == null) return;
    if (quote.isExpired) {
      setState(() => _error = l10n.promotionBuilderQuoteExpired);
      await _updateQuote();
      return;
    }
    if (rateCard.isSlotBased && !quote.slotAvailable) {
      setState(() => _error = l10n.promotionBuilderSelectedSlotUnavailable);
      return;
    }

    setState(() {
      _submitting = true;
      _error = null;
    });

    final messenger = ScaffoldMessenger.of(context);
    final navigator = Navigator.of(context);
    final walletAddress = walletProvider.currentWalletAddress;

    try {
      final submission = await provider.submitPromotionRequest(
        quoteId: quote.quoteId,
        paymentMethod: _paymentMethod,
        idempotencyKey: _ensureIdempotencyKey(quote.quoteId),
        walletAddress: walletAddress,
      );

      if (!mounted) return;

      if (submission == null) {
        setState(() => _error = l10n.promotionBuilderSubmitError);
        return;
      }

      if (_paymentMethod.isKub8) {
        await _settleKub8Payment(submission);
        return;
      }

      // Fiat card - open Stripe checkout
      final launched = await _launchCheckoutUrl(submission.checkoutUrl);
      if (!mounted) return;

      if (launched) {
        setState(() {
          _pendingFiatSubmission = null;
          _submitIdempotencyKey = null;
        });
        messenger.showSnackBar(
          SnackBar(content: Text(l10n.promotionBuilderOpeningCheckout)),
        );
        navigator.pop();
      } else {
        // Keep the idempotency key so retrying reuses the same request and checkout session.
        setState(() => _pendingFiatSubmission = submission);
        messenger.showSnackBar(
          SnackBar(
            content: Text(
              l10n.promotionBuilderCheckoutOpenFailed,
            ),
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        setState(() => _error = _describeSubmitError(e));
      }
    } finally {
      if (mounted) {
        setState(() => _submitting = false);
      }
    }
  }

  /// Sign the KUB8 transfer for `submission` and hand the signature to the backend.
  Future<void> _settleKub8Payment(PromotionRequestSubmission submission) async {
    final l10n = AppLocalizations.of(context)!;
    final provider = context.read<PromotionProvider>();
    final walletProvider = context.read<WalletProvider>();
    final messenger = ScaffoldMessenger.of(context);
    final navigator = Navigator.of(context);
    final walletAddress = walletProvider.currentWalletAddress;
    final payment = submission.kub8Payment;
    if (!walletProvider.walletOperationsAvailable) {
      if (mounted) {
        setState(() {
          _error = 'Wallet is unavailable in this build.';
        });
      }
      return;
    }
    if (payment == null ||
        walletProvider.currentSolanaNetwork.trim().toLowerCase() !=
            payment.cluster.trim().toLowerCase()) {
      setState(() => _error = AppLocalizations.of(context)!
          .promotionBuilderSwitchNetwork(payment?.cluster ?? ''));
      return;
    }

    final outcome = await provider.payPromotionWithKub8(
      submission: submission,
      walletAddress: walletAddress,
      signer: ({
        required String mintAddress,
        required String destinationOwner,
        required BigInt rawAmount,
        required int decimals,
      }) async {
        final record = await walletProvider.sendSplTokenPaymentRaw(
          mintAddress: mintAddress,
          toAddress: destinationOwner,
          rawAmount: rawAmount,
          decimals: decimals,
        );
        if (record == null) {
          throw StateError(
            walletProvider.lastError ?? 'Wallet is unavailable in this build.',
          );
        }
        return record.signature;
      },
    );

    if (!mounted) return;

    if (outcome.isConfirmed) {
      // The balance really changed, so refresh the wallet before leaving.
      unawaited(walletProvider.refreshData());
      setState(() {
        _pendingKub8Submission = null;
        _pendingKub8Signature = null;
        _submitIdempotencyKey = null;
      });
      messenger.showSnackBar(
        SnackBar(content: Text(l10n.promotionBuilderSubmitSuccess)),
      );
      navigator.pop();
      return;
    }

    if (outcome.needsVerificationRetry) {
      // The transfer is on chain. Retrying must verify the existing signature, never sign again.
      unawaited(walletProvider.refreshData());
      setState(() {
        _pendingKub8Submission = submission;
        _pendingKub8Signature = outcome.signature;
        _error = outcome.message ?? l10n.promotionBuilderPaymentConfirming;
      });
      return;
    }

    setState(() {
      _error = outcome.message ?? l10n.promotionBuilderSubmitError;
    });
  }

  /// Retry verification of a transfer that is already on chain.
  Future<void> _retryKub8Verification() async {
    final provider = context.read<PromotionProvider>();
    final requestId =
        provider.pendingKub8RequestId ?? _pendingKub8Submission?.request.id;
    final signature = provider.pendingKub8Signature ?? _pendingKub8Signature;
    if (requestId == null || signature == null) return;

    final l10n = AppLocalizations.of(context)!;
    final walletProvider = context.read<WalletProvider>();
    final messenger = ScaffoldMessenger.of(context);
    final navigator = Navigator.of(context);

    setState(() {
      _submitting = true;
      _error = null;
    });
    try {
      final outcome = await provider.verifyPendingKub8Payment(
        requestId: requestId,
        signature: signature,
        walletAddress: walletProvider.currentWalletAddress,
      );
      if (!mounted) return;
      if (outcome.isConfirmed) {
        unawaited(walletProvider.refreshData());
        setState(() {
          _pendingKub8Submission = null;
          _pendingKub8Signature = null;
          _submitIdempotencyKey = null;
        });
        messenger.showSnackBar(
          SnackBar(content: Text(l10n.promotionBuilderSubmitSuccess)),
        );
        navigator.pop();
        return;
      }
      setState(() {
        _error = outcome.message ?? l10n.promotionBuilderPaymentConfirming;
      });
    } finally {
      if (mounted) {
        setState(() => _submitting = false);
      }
    }
  }

  String _describeSubmitError(Object error) {
    final l10n = AppLocalizations.of(context)!;
    final text = error.toString();
    if (text.contains('QUOTE_EXPIRED')) {
      return l10n.promotionBuilderQuoteExpired;
    }
    if (text.contains('SLOT_UNAVAILABLE')) {
      return l10n.promotionBuilderSelectedSlotUnavailable;
    }
    if (text.contains('WALLET_SESSION_MISMATCH')) {
      return l10n.promotionBuilderWalletSessionMismatch;
    }
    // Anything else is classified; raw backend text is never shown.
    return KubusFailureCopy.of(l10n, classifyKubusFailure(error)).description;
  }

  Future<void> _retryPendingCheckout() async {
    final submission = _pendingFiatSubmission;
    if (submission == null) return;

    final l10n = AppLocalizations.of(context)!;
    final messenger = ScaffoldMessenger.of(context);
    final navigator = Navigator.of(context);

    setState(() => _submitting = true);
    try {
      final launched = await _launchCheckoutUrl(submission.checkoutUrl);
      if (!mounted) return;

      if (launched) {
        setState(() => _pendingFiatSubmission = null);
        messenger.showSnackBar(
          SnackBar(content: Text(l10n.promotionBuilderOpeningCheckout)),
        );
        navigator.pop();
        return;
      }

      messenger.showSnackBar(
        SnackBar(content: Text(l10n.promotionBuilderCheckoutOpenFailed)),
      );
    } finally {
      if (mounted) {
        setState(() => _submitting = false);
      }
    }
  }

  Future<bool> _launchCheckoutUrl(String? rawUrl) async {
    final trimmedUrl = rawUrl?.trim() ?? '';
    if (trimmedUrl.isEmpty || !SupportLinks.isHttpUrl(trimmedUrl)) {
      return false;
    }

    final uri = Uri.tryParse(trimmedUrl);
    if (uri == null) return false;

    try {
      return await launchUrl(uri, mode: SupportLinks.preferredLaunchMode);
    } catch (_) {
      return false;
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final l10n = AppLocalizations.of(context)!;

    return Consumer2<PromotionProvider, WalletProvider>(
      builder: (context, promotionProvider, walletProvider, _) {
        final rateCards = promotionProvider.rateCardsFor(widget.entityType);
        final quote = promotionProvider.currentQuote;
        final availability = promotionProvider.currentSlotAvailability;
        final alternatives = promotionProvider.currentAlternatives;

        // KUB8 is identified by the canonical mint the backend issued in the quote, never by a
        // token symbol. A token that calls itself "KUB8" but has a different mint is ignored.
        final kub8Mint = quote?.kub8?.mintAddress ??
            promotionProvider.config.kub8MintAddress ??
            ApiKeys.kub8MintAddress;
        final kub8Decimals = quote?.kub8?.decimals ??
            promotionProvider.config.kub8Decimals ??
            ApiKeys.kub8Decimals;
        final kub8Token = walletProvider.getTokenByMint(kub8Mint);
        final kub8Balance = kub8Token?.balance ?? 0.0;
        final kub8BalanceRaw =
            walletProvider.kub8RawBalanceForMint(kub8Mint, kub8Decimals);
        final kub8RequiredRaw = quote?.kub8?.amountRaw;

        final isKub8 = _paymentMethod.isKub8;
        final kub8Supported = quote?.supportsKub8 ?? false;
        // Balance gating is UX only: the backend still verifies the real on-chain transfer.
        final hasEnoughKub8 =
            kub8RequiredRaw == null ? false : kub8BalanceRaw >= kub8RequiredRaw;
        // What the wallet is shown to hold comes from the same raw units the
        // eligibility check used, truncated, so a shortfall can never read
        // as enough (9.996 held against 10 required is shown as 9.996).
        final kub8AvailableText =
            formatTokenRawFloor(kub8BalanceRaw, kub8Decimals);
        final canSignKub8 = walletProvider.canTransact;

        final hasPendingFiatCheckout =
            _paymentMethod == PromotionPaymentMethod.fiatCard &&
                _pendingFiatSubmission != null;
        final hasPendingKub8Verification = isKub8 &&
            (promotionProvider.pendingKub8Signature != null ||
                _pendingKub8Submission != null);

        final quoteUsable = quote != null &&
            !quote.isExpired &&
            !_loadingQuote &&
            !promotionProvider.quoteLoading;

        final canSubmit = hasPendingFiatCheckout ||
            hasPendingKub8Verification ||
            (_selectedRateCard != null &&
                quoteUsable &&
                !_submitting &&
                (quote.slotAvailable || !_selectedRateCard!.isSlotBased) &&
                quote.allows(_paymentMethod) &&
                // Fiat submission is never blocked by a KUB8 balance.
                (!isKub8 || (kub8Supported && canSignKub8 && hasEnoughKub8)));

        return Padding(
          padding: const EdgeInsets.symmetric(horizontal: KubusSpacing.lg),
          child: ListView(
            key: const Key('promotionBuilderListView'),
            children: [
              Padding(
                padding: const EdgeInsets.symmetric(vertical: KubusSpacing.sm),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      l10n.promotionBuilderPromoteEntityTitle(
                          widget.entityLabel),
                      style: theme.textTheme.headlineSmall?.copyWith(
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    const SizedBox(height: KubusSpacing.xs),
                    Text(
                      l10n.promotionBuilderHeaderSubtitle,
                      style: theme.textTheme.bodyMedium?.copyWith(
                        color: colors.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: KubusSpacing.lg),

              // Tier selection
              Text(
                l10n.promotionBuilderSelectTierTitle,
                style: theme.textTheme.titleSmall?.copyWith(
                  fontWeight: FontWeight.w600,
                ),
              ),
              const SizedBox(height: 12),
              if (rateCards.isEmpty) ...[
                Text(
                  l10n.promotionBuilderNoRatesAvailable,
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: colors.onSurfaceVariant,
                  ),
                ),
                const SizedBox(height: 16),
              ],
              ...rateCards.map((rateCard) {
                return Padding(
                  padding: const EdgeInsets.only(bottom: 12),
                  child: TierSelectionCard(
                    rateCard: rateCard,
                    isSelected: _selectedRateCard?.id == rateCard.id,
                    onTap: () {
                      _onSelectionChanged(() {
                        _selectedRateCard = rateCard;
                        if (rateCard.isSlotBased) {
                          _selectedSlot ??= 1;
                        } else {
                          _selectedSlot = null;
                        }
                      });
                    },
                  ),
                );
              }),
              const SizedBox(height: 16),

              // Duration slider
              if (_selectedRateCard != null) ...[
                DurationSlider(
                  value: _durationDays,
                  min: _selectedRateCard!.minDays,
                  max: _selectedRateCard!.maxDays,
                  discountPercent:
                      _selectedRateCard!.getDiscountPercent(_durationDays),
                  onChanged: (days) {
                    _onSelectionChanged(() => _durationDays = days);
                  },
                ),
                const SizedBox(height: 24),
              ],

              // Slot selection (for premium tier)
              if (_selectedRateCard != null &&
                  _selectedRateCard!.isSlotBased &&
                  availability != null) ...[
                SlotAvailabilityGrid(
                  availability: availability,
                  selectedSlot: _selectedSlot,
                  alternatives: alternatives,
                  onSlotSelected: (slot) {
                    final promotionProvider = context.read<PromotionProvider>();
                    _onSelectionChanged(() => _selectedSlot = slot).then((_) {
                      if (!mounted) return;
                      // If slot is unavailable, load alternatives
                      final newAvailability =
                          promotionProvider.currentSlotAvailability;
                      if (newAvailability?.slots != null) {
                        final slotInfo = newAvailability!.slots!
                            .where((s) => s.slotIndex == slot)
                            .firstOrNull;
                        if (slotInfo != null && !slotInfo.isAvailable) {
                          _loadAlternatives();
                        }
                      }
                    });
                  },
                  onAlternativeSelected: (alt) {
                    _onSelectionChanged(() {
                      _startDate = DateTime.parse(alt.startDate);
                    });
                  },
                ),
                const SizedBox(height: 24),
              ],

              // Start date picker
              if (_selectedRateCard != null) ...[
                _StartDatePicker(
                  startDate: _startDate,
                  // The booking horizon is served by the backend and applies to the START date,
                  // so a selectable date can never be rejected later for being too far out.
                  maxDaysAhead: promotionProvider.config.maxBookingDaysAhead,
                  onChanged: (date) {
                    _onSelectionChanged(() => _startDate = date);
                  },
                  onRouteOpened: widget.onRouteOpened,
                ),
                const SizedBox(height: 24),
              ],

              // Price summary
              if (quote != null) ...[
                PriceSummaryCard(
                  quote: quote,
                  selectedPaymentMethod: _paymentMethod,
                  kub8Balance: kub8Balance,
                  hasEnoughKub8: kub8RequiredRaw == null ? null : hasEnoughKub8,
                  kub8AvailableText: kub8AvailableText,
                  onPaymentMethodChanged: (method) {
                    setState(() {
                      _paymentMethod = method;
                      if (_paymentMethod != PromotionPaymentMethod.fiatCard) {
                        _pendingFiatSubmission = null;
                      }
                    });
                  },
                ),
                const SizedBox(height: 24),
              ],

              // Loading indicator
              if (_loadingQuote)
                const Center(
                  child: Padding(
                    padding: EdgeInsets.all(KubusSpacing.md),
                    child: InlineLoading(tileSize: 4),
                  ),
                ),

              // Error message
              if (_error != null) ...[
                _PromotionNotice(
                  icon: Icons.error_outline,
                  tone: KubusStatusTone.negative,
                  message: _error!,
                ),
                const SizedBox(height: KubusSpacing.md),
              ],

              // KUB8 payment readiness. The exact required and available amounts are shown so
              // an insufficient balance is obvious before the user tries to pay.
              if (isKub8 && quote != null) ...[
                _Kub8PaymentStatus(
                  supported: kub8Supported,
                  canSign: canSignKub8,
                  hasEnough: hasEnoughKub8,
                  requiredAmount: quote.kub8?.amount ?? '0',
                  availableAmount: kub8AvailableText,
                  pendingVerification: hasPendingKub8Verification,
                  stage: promotionProvider.kub8Stage,
                ),
                const SizedBox(height: KubusSpacing.md),
              ],

              // Submit button
              Padding(
                padding: EdgeInsets.zero,
                child: SizedBox(
                  width: double.infinity,
                  child: ElevatedButton.icon(
                    key: const Key('promotionBuilderSubmitButton'),
                    onPressed: canSubmit
                        ? (hasPendingKub8Verification
                            ? _retryKub8Verification
                            : (hasPendingFiatCheckout
                                ? _retryPendingCheckout
                                : _submit))
                        : null,
                    icon: _submitting
                        ? const SizedBox(
                            width: 18,
                            height: 18,
                            child: InlineLoading(tileSize: 4),
                          )
                        : Icon(hasPendingKub8Verification
                            ? Icons.refresh
                            : (hasPendingFiatCheckout
                                ? Icons.open_in_new
                                : Icons.campaign_outlined)),
                    label: Text(
                      _submitting
                          ? l10n.promotionBuilderSubmitting
                          : (hasPendingKub8Verification
                              ? l10n.promotionBuilderVerifyPayment
                              : (hasPendingFiatCheckout
                                  ? l10n.promotionBuilderContinuePayment
                                  : l10n.promotionBuilderSubmitButton)),
                    ),
                    style: ElevatedButton.styleFrom(
                      minimumSize: const Size.fromHeight(48),
                    ),
                  ),
                ),
              ),
              const SizedBox(height: KubusSpacing.xl),

              // Active/scheduled promotions section
              _ScheduledPromotionsSection(
                entityType: widget.entityType,
                entityId: widget.entityId,
                onRouteOpened: widget.onRouteOpened,
              ),
              const SizedBox(height: 16),
            ],
          ),
        );
      },
    );
  }
}

/// Section showing scheduled/active promotions with cancellation option
class _ScheduledPromotionsSection extends StatelessWidget {
  const _ScheduledPromotionsSection({
    required this.entityType,
    required this.entityId,
    this.onRouteOpened,
  });

  final void Function(Route<dynamic>?)? onRouteOpened;
  final PromotionEntityType entityType;
  final String entityId;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final provider = context.watch<PromotionProvider>();
    // Filter to requests for this entity that are not yet completed/rejected
    final requests = provider.myRequests.where((r) {
      if (r.entityType != entityType) return false;
      if (r.targetEntityId != entityId) return false;
      final status = r.reviewStatus.toLowerCase();
      return status == 'pending_review' ||
          status == 'pending' ||
          status == 'approved' ||
          status == 'active';
    }).toList();

    if (requests.isEmpty) return const SizedBox.shrink();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Divider(height: 32),
        Text(
          AppLocalizations.of(context)!.promotionBuilderScheduledTitle,
          style: theme.textTheme.titleSmall?.copyWith(
            fontWeight: FontWeight.w600,
          ),
        ),
        const SizedBox(height: 12),
        ...requests.map((request) => _ScheduledPromotionTile(
            request: request, onRouteOpened: onRouteOpened)),
      ],
    );
  }
}

/// Tile showing a single scheduled promotion with cancel option
class _ScheduledPromotionTile extends StatefulWidget {
  const _ScheduledPromotionTile({required this.request, this.onRouteOpened});

  final void Function(Route<dynamic>?)? onRouteOpened;
  final PromotionRequest request;

  @override
  State<_ScheduledPromotionTile> createState() =>
      _ScheduledPromotionTileState();
}

class _ScheduledPromotionTileState extends State<_ScheduledPromotionTile> {
  bool _cancelling = false;

  Future<void> _cancelRequest() async {
    final scaffold = ScaffoldMessenger.of(context);
    final provider = context.read<PromotionProvider>();
    final l10n = AppLocalizations.of(context)!;

    final confirmed = await showKubusDialog<bool>(
      context: context,
      builder: (ctx) {
        widget.onRouteOpened?.call(ModalRoute.of(ctx));
        return KubusAlertDialog(
          size: KubusDialogSize.compact,
          title: Text(l10n.promotionBuilderCancelDialogTitle),
          content: Text(
            l10n.promotionBuilderCancelDialogBody,
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(false),
              child: Text(l10n.promotionBuilderCancelKeepAction),
            ),
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(true),
              child: Text(l10n.promotionBuilderCancelConfirmAction),
            ),
          ],
        );
      },
    );

    if (confirmed != true || !mounted) return;

    setState(() => _cancelling = true);
    try {
      final result = await provider.cancelRequest(widget.request.id);
      if (!mounted) return;
      setState(() => _cancelling = false);

      if (result.cancelled) {
        scaffold.showSnackBar(SnackBar(
          content: Text(result.refundProcessed
              ? l10n.promotionBuilderCancelRefundProcessed
              : l10n.promotionBuilderCancelSuccess),
        ));
      } else {
        scaffold.showSnackBar(SnackBar(
          content: Text(result.message.isNotEmpty
              ? result.message
              : l10n.promotionBuilderCancelFailed),
        ));
      }
    } catch (e) {
      if (!mounted) return;
      setState(() => _cancelling = false);
      scaffold.showSnackBar(SnackBar(
        content: Text(l10n.promotionBuilderCancelFailed),
      ));
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final request = widget.request;
    final status = request.reviewStatus.toLowerCase();
    final canCancel = status == 'pending_review' ||
        status == 'pending' ||
        status == 'approved';

    return KubusFlatPanel(
      margin: const EdgeInsets.only(bottom: KubusSpacing.sm),
      padding: const EdgeInsets.all(KubusSpacing.sm + KubusSpacing.xs),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Flexible(
                      child: KubusStatusText(
                        label: _statusLabel(status),
                        tone: _statusTone(status),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 4),
                if (request.scheduledStartAt != null)
                  Text(
                    AppLocalizations.of(context)!.promotionBuilderStartsOn(
                      _formatDate(context, request.scheduledStartAt!),
                    ),
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: colors.onSurfaceVariant,
                    ),
                  ),
              ],
            ),
          ),
          if (canCancel && !_cancelling)
            IconButton(
              icon: const Icon(Icons.cancel_outlined),
              tooltip:
                  AppLocalizations.of(context)!.promotionBuilderCancelTooltip,
              onPressed: _cancelRequest,
            )
          else if (_cancelling)
            const SizedBox(
              width: 24,
              height: 24,
              child: InlineLoading(tileSize: 4),
            ),
        ],
      ),
    );
  }

  String _statusLabel(String status) {
    final l10n = AppLocalizations.of(context)!;
    switch (status) {
      case 'pending_review':
      case 'pending':
        return l10n.promotionStatusPendingReview;
      case 'approved':
        return l10n.promotionStatusApproved;
      case 'active':
        return l10n.promotionStatusActive;
      default:
        return status;
    }
  }

  KubusStatusTone _statusTone(String status) {
    switch (status) {
      case 'pending_review':
      case 'pending':
        return KubusStatusTone.warning;
      case 'approved':
      case 'active':
        return KubusStatusTone.positive;
      default:
        return KubusStatusTone.neutral;
    }
  }

  String _formatDate(BuildContext context, DateTime date) {
    return MaterialLocalizations.of(context).formatMediumDate(date);
  }
}

/// Shows whether this wallet can actually pay the quoted KUB8 amount, and how far off it is.
///
/// This is a UX affordance only. The backend verifies the real on-chain transfer before a
/// promotion is treated as paid, so nothing here is trusted as a financial fact.
class _Kub8PaymentStatus extends StatelessWidget {
  const _Kub8PaymentStatus({
    required this.supported,
    required this.canSign,
    required this.hasEnough,
    required this.requiredAmount,
    required this.availableAmount,
    required this.pendingVerification,
    required this.stage,
  });

  final bool supported;
  final bool canSign;
  final bool hasEnough;
  final String requiredAmount;
  final String availableAmount;
  final bool pendingVerification;
  final Kub8PaymentStage stage;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;

    String message;
    IconData icon;
    KubusStatusTone tone;

    if (!supported) {
      message = l10n.promotionBuilderKub8Unavailable;
      icon = Icons.block_outlined;
      tone = KubusStatusTone.negative;
    } else if (!canSign) {
      message = l10n.promotionBuilderConnectWalletForKub8;
      icon = Icons.account_balance_wallet_outlined;
      tone = KubusStatusTone.warning;
    } else if (pendingVerification || stage == Kub8PaymentStage.submitted) {
      message = l10n.promotionBuilderPaymentConfirming;
      icon = Icons.hourglass_bottom;
      tone = KubusStatusTone.warning;
    } else if (!hasEnough) {
      message = '${l10n.promotionBuilderKub8Required}: $requiredAmount KUB8 · '
          '${l10n.promotionBuilderKub8Available}: $availableAmount KUB8';
      icon = Icons.warning_amber;
      tone = KubusStatusTone.negative;
    } else {
      message = '${l10n.promotionBuilderKub8Required}: $requiredAmount KUB8 · '
          '${l10n.promotionBuilderKub8Available}: $availableAmount KUB8';
      icon = Icons.check_circle_outline;
      tone = KubusStatusTone.positive;
    }

    return _PromotionNotice(
      key: const Key('promotionBuilderKub8Status'),
      icon: icon,
      tone: tone,
      message: message,
    );
  }
}

/// Flat notice with a status-toned leading rule (never colour alone).
class _PromotionNotice extends StatelessWidget {
  const _PromotionNotice({
    super.key,
    required this.icon,
    required this.tone,
    required this.message,
  });

  final IconData icon;
  final KubusStatusTone tone;
  final String message;

  @override
  Widget build(BuildContext context) {
    final roles = KubusColorRoles.of(context);
    final color = kubusStatusToneColor(roles, tone);
    return Semantics(
      liveRegion: true,
      container: true,
      child: Container(
        padding: const EdgeInsets.all(KubusSpacing.sm + KubusSpacing.xs),
        decoration: BoxDecoration(
          color: roles.surface,
          borderRadius: BorderRadius.circular(KubusRadius.surface),
          border: Border.all(color: roles.rule),
        ),
        foregroundDecoration: BoxDecoration(
          border: Border(left: BorderSide(color: color, width: 3)),
        ),
        child: Row(
          children: [
            ExcludeSemantics(child: Icon(icon, color: color, size: 20)),
            const SizedBox(width: KubusSpacing.sm),
            Expanded(
              child: Text(
                message,
                style: KubusTextStyles.detailBody.copyWith(
                  color: roles.foreground,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _StartDatePicker extends StatelessWidget {
  const _StartDatePicker({
    required this.startDate,
    required this.maxDaysAhead,
    required this.onChanged,
    this.onRouteOpened,
  });

  final DateTime startDate;
  final int maxDaysAhead;
  final ValueChanged<DateTime> onChanged;
  final void Function(Route<dynamic>?)? onRouteOpened;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final roles = KubusColorRoles.of(context);
    final l10n = AppLocalizations.of(context)!;
    final now = DateTime.now();
    final isToday = startDate.year == now.year &&
        startDate.month == now.month &&
        startDate.day == now.day;

    return KubusFlatPanel(
      padding: const EdgeInsets.all(KubusSpacing.md),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            l10n.promotionBuilderStartDateTitle,
            style: theme.textTheme.titleSmall?.copyWith(
              fontWeight: FontWeight.w600,
            ),
          ),
          const SizedBox(height: KubusSpacing.sm),
          Row(
            children: [
              Expanded(
                child: _QuickDateChip(
                  label: l10n.promotionBuilderStartImmediately,
                  isSelected: isToday,
                  onTap: () => onChanged(now),
                ),
              ),
              const SizedBox(width: KubusSpacing.sm),
              Expanded(
                child: GestureDetector(
                  onTap: () async {
                    final picked = await showDatePicker(
                      context: context,
                      initialDate: startDate,
                      firstDate: now,
                      lastDate: now.add(Duration(days: maxDaysAhead)),
                      builder: (pickerContext, child) {
                        onRouteOpened?.call(ModalRoute.of(pickerContext));
                        return child!;
                      },
                    );
                    if (picked != null) {
                      onChanged(picked);
                    }
                  },
                  child: KubusFlatSelectable(
                    onTap: null,
                    selected: !isToday,
                    padding: const EdgeInsets.symmetric(
                      horizontal: KubusSpacing.md,
                      vertical: KubusSpacing.sm + KubusSpacing.xs,
                    ),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Icon(
                          Icons.calendar_today,
                          size: 18,
                          color: !isToday
                              ? roles.foreground
                              : colors.onSurfaceVariant,
                        ),
                        const SizedBox(width: KubusSpacing.sm),
                        Text(
                          _formatDate(context, startDate),
                          style: theme.textTheme.labelLarge?.copyWith(
                            color: !isToday
                                ? roles.foreground
                                : colors.onSurfaceVariant,
                            fontWeight:
                                !isToday ? FontWeight.w600 : FontWeight.normal,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  String _formatDate(BuildContext context, DateTime date) {
    return MaterialLocalizations.of(context).formatMediumDate(date);
  }
}

class _QuickDateChip extends StatelessWidget {
  const _QuickDateChip({
    required this.label,
    required this.isSelected,
    required this.onTap,
  });

  final String label;
  final bool isSelected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final roles = KubusColorRoles.of(context);

    return KubusFlatSelectable(
      onTap: onTap,
      selected: isSelected,
      padding: const EdgeInsets.symmetric(
        horizontal: KubusSpacing.md,
        vertical: KubusSpacing.sm + KubusSpacing.xs,
      ),
      child: Text(
        label,
        textAlign: TextAlign.center,
        style: theme.textTheme.labelLarge?.copyWith(
          color: isSelected ? roles.foreground : colors.onSurfaceVariant,
          fontWeight: isSelected ? FontWeight.w600 : FontWeight.normal,
        ),
      ),
    );
  }
}
