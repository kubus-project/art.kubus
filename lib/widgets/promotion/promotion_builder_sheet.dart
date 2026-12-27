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
import '../../services/account_identity.dart';
import '../../utils/design_tokens.dart';
import '../../utils/kubus_color_roles.dart';
import '../../utils/kubus_family_tokens.dart';
import '../glass_components.dart';
import '../../utils/support_links.dart';
import 'duration_slider.dart';
import 'price_summary_card.dart';
import 'promotion_parts.dart';
import 'slot_availability_grid.dart';
import 'tier_selection_card.dart';
import '../../utils/token_amount_display.dart';
import '../kubus_button.dart';
import '../dashboard/kubus_dashboard_chrome.dart';
import '../states/kubus_product_states.dart';
import '../../widgets/kubus_snackbar.dart';
import '../../widgets/common/kubus_account_watch.dart';
import '../common/kubus_stock_icon.dart';

/// Shows the dynamic promotion builder sheet
Future<void> showPromotionBuilderSheet({
  required BuildContext context,
  required PromotionEntityType entityType,
  required String entityId,
  required String entityLabel,
  bool requestsOnly = false,
  bool loadRequests = true,
  void Function(Route<dynamic>?)? onRouteOpened,
}) async {
  final provider = context.read<PromotionProvider>();
  if (!requestsOnly) await provider.loadRateCards(entityType);
  if (loadRequests) await provider.loadMyRequests(force: true);
  if (!context.mounted) return;

  await showAccountModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    showDragHandle: false,
    useSafeArea: true,
    // A panel, not the whole width, on a wide window.
    constraints: const BoxConstraints(maxWidth: 600),
    backgroundColor: Colors.transparent,
    builder: (sheetContext) {
      onRouteOpened?.call(ModalRoute.of(sheetContext));
      final height = MediaQuery.of(sheetContext).size.height * 0.8;
      return BackdropGlassSheet(
        enableBlur: false,
        // Opaque: a tint over the barrier reads muddy and drops contrast.
        fallbackMinOpacity: 1,
        backgroundColor: KubusFamilyColors.of(sheetContext).ground,
        padding: const EdgeInsets.only(top: KubusSpace.s13),
        child: SizedBox(
          height: height,
          child: _PromotionBuilderSheet(
            entityType: entityType,
            entityId: entityId,
            entityLabel: entityLabel,
            requestsOnly: requestsOnly,
            onRouteOpened: onRouteOpened,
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
    this.requestsOnly = false,
    this.onRouteOpened,
  });

  final PromotionEntityType entityType;
  final String entityId;
  final String entityLabel;
  final bool requestsOnly;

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

  /// Placement, dates, payment.
  static const int _steps = 3;
  int _step = 0;
  final ScrollController _scroll = ScrollController();

  bool _loadingQuote = false;
  bool _submitting = false;
  String? _error;

  /// Stable across retries of one submit attempt, so a lost response cannot create a second
  /// promotion request. Cleared whenever the selection changes or the attempt completes.
  String? _submitIdempotencyKey;

  (String?, String, String) _payer(WalletProvider wallet) => (
        wallet.currentWalletAddress,
        wallet.currentSolanaNetwork.trim().toLowerCase(),
        AccountIdentity.accountKey,
      );
  int _quoteRequestGeneration = 0;

  @override
  void initState() {
    super.initState();
    if (widget.requestsOnly) return;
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
    // A transfer already on chain waits on the payment step.
    final payer = _payer(context.read<WalletProvider>());
    if (context.read<PromotionProvider>().pendingKub8For(payer.$1, payer.$2) !=
        null) {
      _step = _steps - 1;
      _paymentMethod = PromotionPaymentMethod.kub8Spl;
    }
    // The first quote is still deferred: it is a network call that calls
    // setState when it lands.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || _selectedRateCard == null) return;
      _updateQuote();
    });
  }

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  void _goTo(int step) {
    setState(() => _step = step);
    if (_scroll.hasClients) _scroll.jumpTo(0);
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
    final payer = _payer(walletProvider);
    if (_submitting || provider.signingKub8For(payer.$1, payer.$2)) return;
    if (provider.pendingKub8For(payer.$1, payer.$2) != null) {
      await _retryKub8Verification();
      return;
    }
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
    final walletAddress = walletProvider.currentWalletAddress;

    try {
      final submission = await provider.submitPromotionRequest(
        quoteId: quote.quoteId,
        paymentMethod: _paymentMethod,
        idempotencyKey: _ensureIdempotencyKey(quote.quoteId),
        walletAddress: walletAddress,
      );

      if (!mounted || payer != _payer(walletProvider)) return;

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
        messenger.showKubusSnackBar(
          SnackBar(content: Text(l10n.promotionBuilderOpeningCheckout)),
        );
        if (mounted) closeKubusRoute(context);
      } else {
        // Keep the idempotency key so retrying reuses the same request and checkout session.
        setState(() => _pendingFiatSubmission = submission);
        messenger.showKubusSnackBar(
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
    final walletAddress = walletProvider.currentWalletAddress;
    final payer = _payer(walletProvider);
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
        if (!mounted || payer != _payer(walletProvider)) {
          throw StateError('Payment wallet changed.');
        }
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

    if (!mounted || payer != _payer(walletProvider)) return;

    if (outcome.isConfirmed) {
      // The balance really changed, so refresh the wallet before leaving.
      unawaited(walletProvider.refreshData());
      setState(() {
        _submitIdempotencyKey = null;
      });
      messenger.showKubusSnackBar(
        SnackBar(content: Text(l10n.promotionBuilderSubmitSuccess)),
      );
      if (mounted) closeKubusRoute(context);
      return;
    }

    if (outcome.needsVerificationRetry) {
      // The verification action and status read the scoped provider record.
      unawaited(walletProvider.refreshData());
      return;
    }

    setState(() {
      _error = l10n.promotionBuilderSubmitError;
    });
  }

  /// Retry verification of a transfer that is already on chain.
  Future<void> _retryKub8Verification() async {
    final provider = context.read<PromotionProvider>();

    final l10n = AppLocalizations.of(context)!;
    final walletProvider = context.read<WalletProvider>();
    final payer = _payer(walletProvider);
    final payment = provider.pendingKub8For(payer.$1, payer.$2);
    if (_submitting || payment == null || payment.signature.isEmpty) return;
    final messenger = ScaffoldMessenger.of(context);

    setState(() {
      _submitting = true;
      _error = null;
    });
    try {
      final outcome = await provider.verifyPendingKub8Payment(
        requestId: payment.requestId,
        signature: payment.signature,
        walletAddress: walletProvider.currentWalletAddress,
      );
      if (!mounted || payer != _payer(walletProvider)) return;
      if (outcome.isConfirmed) {
        unawaited(walletProvider.refreshData());
        setState(() {
          _submitIdempotencyKey = null;
        });
        messenger.showKubusSnackBar(
          SnackBar(content: Text(l10n.promotionBuilderSubmitSuccess)),
        );
        if (mounted) closeKubusRoute(context);
        return;
      }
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

    setState(() => _submitting = true);
    try {
      final launched = await _launchCheckoutUrl(submission.checkoutUrl);
      if (!mounted) return;

      if (launched) {
        setState(() => _pendingFiatSubmission = null);
        messenger.showKubusSnackBar(
          SnackBar(content: Text(l10n.promotionBuilderOpeningCheckout)),
        );
        if (mounted) closeKubusRoute(context);
        return;
      }

      messenger.showKubusSnackBar(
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
    final l10n = AppLocalizations.of(context)!;

    return Consumer2<PromotionProvider, WalletProvider>(
      builder: (context, promotionProvider, walletProvider, _) {
        if (widget.requestsOnly) {
          return _myRequestsOnly(context, promotionProvider);
        }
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
        final payer = _payer(walletProvider);
        final pending = promotionProvider.pendingKub8For(payer.$1, payer.$2);
        final hasPendingKub8Verification = pending != null;
        final signing = promotionProvider.signingKub8For(payer.$1, payer.$2);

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

        final family = KubusFamilyColors.of(context);
        final slotTaken = _selectedRateCard != null &&
            _selectedRateCard!.isSlotBased &&
            quote != null &&
            !quote.slotAvailable;

        Widget heading(String text) => Padding(
              padding: const EdgeInsets.only(bottom: KubusSpace.s13),
              child: Semantics(
                header: true,
                child: Text(
                  text,
                  style: promotionText(context, 17, FontWeight.w800),
                ),
              ),
            );

        final placement = <Widget>[
          heading(l10n.promotionBuilderSelectTierTitle),
          if (rateCards.isEmpty)
            Text(
              l10n.promotionBuilderNoRatesAvailable,
              style: promotionText(context, 15, FontWeight.w500, muted: true),
            ),
          ...rateCards.map((rateCard) {
            return Padding(
              padding: const EdgeInsets.only(bottom: KubusSpace.s21),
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
        ];

        final dates = <Widget>[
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
            const SizedBox(height: KubusSpace.s34),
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
            const SizedBox(height: KubusSpace.s34),
          ],
          if (_selectedRateCard != null)
            _StartDatePicker(
              startDate: _startDate,
              // The booking horizon is served by the backend and applies to
              // the START date, so a selectable date can never be rejected
              // later for being too far out.
              maxDaysAhead: promotionProvider.config.maxBookingDaysAhead,
              onChanged: (date) {
                _onSelectionChanged(() => _startDate = date);
              },
              onRouteOpened: widget.onRouteOpened,
            ),
          if (slotTaken) ...[
            const SizedBox(height: KubusSpace.s21),
            PromotionNotice(
              message: l10n.promotionBuilderSelectedSlotUnavailable,
              tone: KubusColorRoles.of(context).error,
            ),
          ],
        ];

        final payment = <Widget>[
          heading(l10n.promotionBuilderPriceSummaryTitle),
          if (hasPendingKub8Verification)
            PromotionNotice(
              key: const Key('promotionBuilderKub8Status'),
              tone: kubusStatusToneColor(
                  KubusColorRoles.of(context), KubusStatusTone.warning),
              message: l10n.promotionBuilderPaymentConfirming,
            )
          else if (quote != null)
            PriceSummaryCard(
              quote: quote,
              selectedPaymentMethod: _paymentMethod,
              kub8Balance: kub8Balance,
              hasEnoughKub8: kub8RequiredRaw == null ? null : hasEnoughKub8,
              kub8AvailableText: kub8AvailableText,
              onPaymentMethodChanged: (method) {
                if (_submitting || signing) return;
                setState(() {
                  _paymentMethod = method;
                  if (_paymentMethod != PromotionPaymentMethod.fiatCard) {
                    _pendingFiatSubmission = null;
                  }
                });
              },
            ),
          // KUB8 payment readiness. The exact required and available amounts
          // are shown so an insufficient balance is obvious before paying.
          if (!hasPendingKub8Verification && isKub8 && quote != null) ...[
            const SizedBox(height: KubusSpace.s21),
            _Kub8PaymentStatus(
              supported: kub8Supported,
              canSign: canSignKub8,
              hasEnough: hasEnoughKub8,
              requiredAmount: quote.kub8?.amount ?? '0',
              availableAmount: kub8AvailableText,
            ),
          ],
        ];

        final next = _step < _steps - 1;
        final VoidCallback? forward = next
            ? (_selectedRateCard == null || (_step == 1 && slotTaken)
                ? null
                : () => _goTo(_step + 1))
            : (canSubmit &&
                    !_submitting &&
                    !signing &&
                    pending?.signature.isEmpty != true
                ? (hasPendingKub8Verification
                    ? _retryKub8Verification
                    : (hasPendingFiatCheckout
                        ? _retryPendingCheckout
                        : _submit))
                : null);
        final label = next
            ? l10n.commonContinue
            : _submitting
                ? l10n.promotionBuilderSubmitting
                : hasPendingKub8Verification
                    ? l10n.promotionBuilderVerifyPayment
                    : hasPendingFiatCheckout
                        ? l10n.promotionBuilderContinuePayment
                        : l10n.promotionBuilderSubmitButton;

        return PopScope(
          canPop: _step == 0,
          onPopInvokedWithResult: (didPop, _) {
            if (!didPop) _goTo(_step - 1);
          },
          child: ListView(
            key: const Key('promotionBuilderListView'),
            controller: _scroll,
            padding: const EdgeInsets.all(KubusSpace.s21),
            children: [
              Semantics(
                header: true,
                child: Text(
                  l10n.promotionBuilderPromoteEntityTitle(widget.entityLabel),
                  style: promotionText(context, 24, FontWeight.w800),
                ),
              ),
              const SizedBox(height: KubusSpace.s8),
              Text(
                l10n.promotionBuilderHeaderSubtitle,
                style: promotionText(context, 15, FontWeight.w500, muted: true),
              ),
              const SizedBox(height: KubusSpace.s21),
              Align(
                alignment: Alignment.centerLeft,
                child: PromotionSteps(
                  step: _step,
                  total: _steps,
                  spoken: l10n.promotionBuilderStepSpoken(_step + 1, _steps),
                ),
              ),
              const SizedBox(height: KubusSpace.s34),
              ...switch (_step) { 0 => placement, 1 => dates, _ => payment },
              if (_loadingQuote)
                const Center(
                  child: Padding(
                    padding: EdgeInsets.all(KubusSpacing.md),
                    child: InlineLoading(tileSize: 4),
                  ),
                ),
              if (_error != null) ...[
                const SizedBox(height: KubusSpace.s21),
                PromotionNotice(
                  message: _error!,
                  tone: KubusColorRoles.of(context).error,
                ),
              ],
              const SizedBox(height: KubusSpace.s34),
              KubusButton(
                key: next
                    ? const Key('promotionBuilderContinueButton')
                    : const Key('promotionBuilderSubmitButton'),
                label: label,
                isFullWidth: true,
                backgroundColor: family.ink,
                foregroundColor: family.ground,
                onPressed: forward,
              ),
              if (_step > 0) ...[
                const SizedBox(height: KubusSpace.s8),
                KubusButton(
                  key: const Key('promotionBuilderBackButton'),
                  label: l10n.commonBack,
                  isFullWidth: true,
                  variant: KubusButtonVariant.quiet,
                  onPressed: _submitting ? null : () => _goTo(_step - 1),
                ),
              ],
              // Active/scheduled promotions of this thing.
              if (_step == 0)
                _ScheduledPromotionsSection(
                  entityType: widget.entityType,
                  entityId: widget.entityId,
                  onRouteOpened: widget.onRouteOpened,
                ),
            ],
          ),
        );
      },
    );
  }

  Widget _myRequestsOnly(
    BuildContext context,
    PromotionProvider promotionProvider,
  ) {
    final l10n = AppLocalizations.of(context)!;
    final requests = promotionProvider.myRequests;
    return ListView(
      padding: const EdgeInsetsDirectional.fromSTEB(
        KubusSpace.s21,
        KubusSpace.s21,
        KubusSpace.s21,
        KubusSpace.s34,
      ),
      children: [
        Semantics(
          header: true,
          child: Text(
            l10n.verificationInstitutionRequestsTitle,
            style: promotionText(context, 24, FontWeight.w800),
          ),
        ),
        const SizedBox(height: KubusSpace.s21),
        for (final request in requests)
          Padding(
            padding: const EdgeInsets.only(bottom: KubusSpace.s21),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  _promotionRequestStatusLabel(
                    l10n,
                    request.reviewStatus.toLowerCase(),
                  ),
                  style: promotionText(context, 17, FontWeight.w700),
                ),
                if (request.scheduledStartAt ?? request.createdAt
                    case final date?)
                  Text(
                    request.scheduledStartAt == null
                        ? MaterialLocalizations.of(context)
                            .formatMediumDate(date)
                        : l10n.promotionBuilderStartsOn(
                            MaterialLocalizations.of(context)
                                .formatMediumDate(date),
                          ),
                    style: promotionText(
                      context,
                      15,
                      FontWeight.w500,
                      muted: true,
                    ),
                  ),
              ],
            ),
          ),
      ],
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
        const SizedBox(height: KubusSpace.s34),
        Text(
          AppLocalizations.of(context)!.promotionBuilderScheduledTitle,
          style: promotionText(context, 17, FontWeight.w800),
        ),
        const SizedBox(height: KubusSpace.s13),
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
              style: kubusDestructiveStyle(ctx, filled: false),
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
        scaffold.showKubusSnackBar(SnackBar(
          content: Text(result.refundProcessed
              ? l10n.promotionBuilderCancelRefundProcessed
              : l10n.promotionBuilderCancelSuccess),
        ));
      } else {
        scaffold.showKubusSnackBar(SnackBar(
          content: Text(result.message.isNotEmpty
              ? result.message
              : l10n.promotionBuilderCancelFailed),
        ));
      }
    } catch (e) {
      if (!mounted) return;
      setState(() => _cancelling = false);
      scaffold.showKubusSnackBar(SnackBar(
        content: Text(l10n.promotionBuilderCancelFailed),
      ));
    }
  }

  @override
  Widget build(BuildContext context) {
    final request = widget.request;
    final status = request.reviewStatus.toLowerCase();
    final canCancel = status == 'pending_review' ||
        status == 'pending' ||
        status == 'approved';

    return Padding(
      padding: const EdgeInsets.only(bottom: KubusSpace.s13),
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
                    style: promotionText(context, 15, FontWeight.w500,
                        muted: true),
                  ),
              ],
            ),
          ),
          if (canCancel && !_cancelling)
            IconButton(
              icon: const KubusStockIcon(Icons.cancel_outlined),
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
    return _promotionRequestStatusLabel(
      AppLocalizations.of(context)!,
      status,
    );
  }

  KubusStatusTone _statusTone(String status) {
    return _promotionRequestStatusTone(status);
  }

  String _formatDate(BuildContext context, DateTime date) {
    return MaterialLocalizations.of(context).formatMediumDate(date);
  }
}

String _promotionRequestStatusLabel(AppLocalizations l10n, String status) {
  switch (status) {
    case 'pending_review':
    case 'pending':
      return l10n.promotionStatusPendingReview;
    case 'approved':
      return l10n.promotionStatusApproved;
    case 'active':
      return l10n.promotionStatusActive;
    case 'rejected':
      return l10n.verificationRequestStatusRejected;
    case 'draft':
      return l10n.commonDraft;
    case 'cancelled':
    case 'canceled':
      return l10n.promotionBuilderCancelSuccess;
    default:
      return status.replaceAll('_', ' ');
  }
}

KubusStatusTone _promotionRequestStatusTone(String status) {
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
  });

  final bool supported;
  final bool canSign;
  final bool hasEnough;
  final String requiredAmount;
  final String availableAmount;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;

    String message;
    KubusStatusTone tone;

    if (!supported) {
      message = l10n.promotionBuilderKub8Unavailable;
      tone = KubusStatusTone.negative;
    } else if (!canSign) {
      message = l10n.promotionBuilderConnectWalletForKub8;
      tone = KubusStatusTone.warning;
    } else if (!hasEnough) {
      message = '${l10n.promotionBuilderKub8Required}: $requiredAmount KUB8 · '
          '${l10n.promotionBuilderKub8Available}: $availableAmount KUB8';
      tone = KubusStatusTone.negative;
    } else {
      message = '${l10n.promotionBuilderKub8Required}: $requiredAmount KUB8 · '
          '${l10n.promotionBuilderKub8Available}: $availableAmount KUB8';
      tone = KubusStatusTone.positive;
    }

    return PromotionNotice(
      key: const Key('promotionBuilderKub8Status'),
      tone: kubusStatusToneColor(KubusColorRoles.of(context), tone),
      message: message,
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
    final l10n = AppLocalizations.of(context)!;
    final now = DateTime.now();
    final isToday = startDate.year == now.year &&
        startDate.month == now.month &&
        startDate.day == now.day;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          l10n.promotionBuilderStartDateTitle,
          style: promotionText(context, 17, FontWeight.w800),
        ),
        const SizedBox(height: KubusSpace.s8),
        Wrap(
          spacing: KubusSpace.s8,
          runSpacing: KubusSpace.s8,
          children: [
            PromotionChoice(
              selected: isToday,
              onTap: () => onChanged(now),
              child: Text(l10n.promotionBuilderStartImmediately),
            ),
            PromotionChoice(
              selected: !isToday,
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
                if (picked != null) onChanged(picked);
              },
              child: Text(_formatDate(context, startDate)),
            ),
          ],
        ),
      ],
    );
  }

  String _formatDate(BuildContext context, DateTime date) {
    return MaterialLocalizations.of(context).formatMediumDate(date);
  }
}
