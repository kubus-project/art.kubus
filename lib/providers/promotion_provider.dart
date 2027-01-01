import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../config/config.dart';
import '../models/promotion.dart';
import '../services/account_identity.dart';
import '../services/backend_api_service.dart';
import '../services/solana_wallet_service.dart'
    show SolanaSubmissionUnknown, SolanaWalletService;

/// How a KUB8 promotion payment is progressing, for UI feedback.
enum Kub8PaymentStage {
  idle,

  /// Waiting for the user to approve the transfer in their wallet.
  awaitingWalletApproval,

  /// The transfer was submitted to the cluster.
  submitted,

  /// The backend is verifying the finalized transaction.
  verifying,

  /// The backend confirmed a real on-chain transfer.
  confirmed,

  failed,
}

/// Outcome of a KUB8 promotion payment attempt.
class Kub8PaymentOutcome {
  const Kub8PaymentOutcome({
    required this.stage,
    this.request,
    this.signature,
    this.message,
  });

  final Kub8PaymentStage stage;
  final PromotionRequest? request;
  final String? signature;
  final String? message;

  bool get isConfirmed => stage == Kub8PaymentStage.confirmed;

  /// The transfer is on chain but not yet verified. The signature must be retried, never
  /// re-signed, otherwise the user could pay twice.
  bool get needsVerificationRetry =>
      stage == Kub8PaymentStage.submitted ||
      stage == Kub8PaymentStage.verifying;
}

/// Signs an SPL transfer of an exact raw amount and returns the submitted signature.
typedef Kub8TransferSigner = Future<String> Function({
  required String mintAddress,
  required String destinationOwner,
  required BigInt rawAmount,
  required int decimals,
});

typedef _Payment = ({
  String requestId,
  String signature,
  String? account,
  String? wallet,
  String? network,
});

class PromotionProvider extends ChangeNotifier {
  final BackendApiService _api;

  PromotionProvider({BackendApiService? api})
      : _api = api ?? BackendApiService() {
    AccountIdentity.addListener(_handleRequestAccountChanged);
  }

  final Map<PromotionEntityType, List<PromotionRateCard>> _rateCardsByType =
      <PromotionEntityType, List<PromotionRateCard>>{};

  final List<PromotionRequest> _myRequests = <PromotionRequest>[];
  String _requestsAccountKey = AccountIdentity.accountKey;
  int _requestsGeneration = 0;
  Future<void>? _requestsLoadFuture;
  bool _requestsLoaded = false;
  List<HomeRail> _homeRails = <HomeRail>[];
  HomeOpeningRecord? _homeOpening;
  String _homeOpeningLocale = '';
  bool _homeRailsReadComplete = false;
  String? _homeError;
  int _homeRailsGeneration = 0;
  int _homeRailsRevision = 0;
  Future<void>? _homeRailsLoad;
  String _homeRailsLoadLocale = '';
  String _homeRailsAnsweredLocale = '';

  bool _rateCardsLoading = false;
  bool _requestsLoading = false;
  bool _featuredLoading = false;
  bool _submitting = false;
  bool _cancelling = false;
  String? _error;
  String _lastFeaturedLocale = '';

  PriceQuote? _currentQuote;
  SlotAvailability? _currentSlotAvailability;
  AlternativeDatesResponse? _currentAlternatives;
  PromotionPolicyConfig _config = PromotionPolicyConfig.defaults;
  bool _configLoaded = false;
  int _configGeneration = 0;
  Future<void>? _configLoad;

  Kub8PaymentStage _kub8Stage = Kub8PaymentStage.idle;
  final _payments = <String, _Payment>{};
  final _signing = <(String, String?, String)>{};
  bool _restored = false;

  bool signingKub8For(String? wallet, String network) =>
      _signing.contains((AccountIdentity.accountKey, wallet, network));

  ({String requestId, String signature})? pendingKub8For(
      String? wallet, String network) {
    for (final p in _payments.values) {
      if ((p.account == null || p.account == AccountIdentity.accountKey) &&
          (p.wallet == null || p.wallet == wallet) &&
          (p.network == null || p.network == network)) {
        return (requestId: p.requestId, signature: p.signature);
      }
    }
    return null;
  }

  /// Where an unverified transfer is recorded across a restart.
  static const String _pendingKub8Key = 'promotion_pending_kub8_payment_v1';

  // Monotonic request generations. Only a response whose generation still matches the latest
  // request may write to state, so a slow earlier response can never overwrite a newer one.
  int _quoteGeneration = 0;
  int _quoteInFlight = 0;
  int _availabilityGeneration = 0;
  int _availabilityInFlight = 0;
  int _alternativesGeneration = 0;

  bool get rateCardsLoading => _rateCardsLoading;
  bool get requestsLoading => _requestsLoading;
  bool get requestsLoaded => _requestsLoaded;
  bool get featuredLoading => _featuredLoading;
  bool get homeRailsReadComplete => _homeRailsReadComplete;
  String? get homeError => _homeError;
  int get homeRailsRevision => _homeRailsRevision;

  /// Whether the read for [locale] is over, with or without a result. Home
  /// waits for this, a short while, before it settles what opens the page.
  bool homeRailsAnsweredFor(String locale) =>
      _homeRailsAnsweredLocale == locale.trim().toLowerCase();
  HomeOpeningRecord? get homeOpening => _homeOpening;
  bool get submitting => _submitting;
  bool get cancelling => _cancelling;
  String? get error => _error;
  String get lastFeaturedLocale => _lastFeaturedLocale;

  /// True while a quote request is outstanding.
  bool get quoteLoading => _quoteInFlight > 0;
  bool get availabilityLoading => _availabilityInFlight > 0;

  PriceQuote? get currentQuote => _currentQuote;
  SlotAvailability? get currentSlotAvailability => _currentSlotAvailability;
  AlternativeDatesResponse? get currentAlternatives => _currentAlternatives;
  PromotionPolicyConfig get config => _config;
  bool get configLoaded => _configLoaded;
  bool get isOpen => _configLoaded && _config.enabled;

  Kub8PaymentStage get kub8Stage => _kub8Stage;

  // Legacy records predate per-wallet indexing. The sheet always uses
  // pendingKub8For so it can also match the active network and signer.
  _Payment? get _pending => _payments.values
      .where((p) => p.wallet == null || p.account == AccountIdentity.accountKey)
      .firstOrNull;
  String? get pendingKub8Signature => _pending?.signature;
  String? get pendingKub8RequestId => _pending?.requestId;

  List<PromotionRateCard> rateCardsFor(PromotionEntityType entityType) =>
      List.unmodifiable(
        _rateCardsByType[entityType] ?? const <PromotionRateCard>[],
      );

  List<PromotionRequest> get myRequests => List.unmodifiable(_myRequests);
  List<HomeRail> get homeRails => List.unmodifiable(_homeRails);

  List<HomeRailItem> railItemsFor(PromotionEntityType entityType) {
    for (final rail in _homeRails) {
      if (rail.entityType == entityType) {
        return List<HomeRailItem>.unmodifiable(rail.items);
      }
    }
    return const <HomeRailItem>[];
  }

  /// Load the backend's scheduling and payment policy. The booking horizon and the canonical
  /// KUB8 mint come from here rather than being duplicated in the client.
  /// Re-reads a transfer that was submitted but never confirmed.
  ///
  /// Restores the request/signature pair so the app can finish verifying the
  /// payment the user already made, instead of presenting the promotion as
  /// unpaid and inviting a second transfer. Returns the request id when there
  /// was one to resume.
  Future<String?> restorePendingKub8Payment() async {
    if (!AppConfig.web3Enabled) return null;
    if (_restored) return pendingKub8RequestId;
    try {
      final prefs = await SharedPreferences.getInstance();
      if (_restored) return pendingKub8RequestId;
      for (final key in prefs.getKeys().where(
          (k) => k == _pendingKub8Key || k.startsWith('$_pendingKub8Key.'))) {
        final data = jsonDecode(prefs.getString(key)!);
        if (data is! Map<String, dynamic>) continue;
        final id = data['requestId'];
        final signature = data['signature'];
        if (id is! String || id.isEmpty || signature is! String) continue;
        _payments[id] ??= (
          requestId: id,
          signature: signature,
          account: data['account'] as String?,
          wallet: data['wallet'] as String?,
          network: data['network'] as String?,
        );
      }
      _restored = true;
      if (_payments.isNotEmpty) _setKub8Stage(Kub8PaymentStage.submitted);
      return pendingKub8RequestId;
    } catch (e) {
      AppConfig.debugPrint(
          'PromotionProvider.restorePendingKub8Payment failed: $e');
      return null;
    }
  }

  String _storageKey(_Payment p) =>
      p.wallet == null ? _pendingKub8Key : '$_pendingKub8Key.${p.requestId}';

  Future<void> _rememberPendingKub8Payment(_Payment p,
      {bool beforeSend = false}) async {
    if (!AppConfig.web3Enabled) return;
    try {
      final prefs = await SharedPreferences.getInstance();
      final saved = await prefs.setString(
        _storageKey(p),
        jsonEncode(<String, String>{
          'requestId': p.requestId,
          'signature': p.signature,
          if (p.account case final account?) 'account': account,
          if (p.wallet case final wallet?) 'wallet': wallet,
          if (p.network case final network?) 'network': network,
        }),
      );
      if (!saved) throw StateError('Could not retain payment status.');
    } catch (e) {
      if (beforeSend) rethrow;
      // Best effort. Failing to write must not stop a transfer that has already
      // happened from being verified now, while this process is still alive.
      AppConfig.debugPrint(
          'PromotionProvider could not record the pending payment: $e');
    }
  }

  Future<void> _forgetPendingKub8Payment(_Payment p) async {
    if (!AppConfig.web3Enabled) return;
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.remove(_storageKey(p));
    } catch (e) {
      AppConfig.debugPrint(
          'PromotionProvider could not clear the pending payment: $e');
    }
  }

  Future<void> loadConfig({bool force = false}) {
    if (_configLoaded && !force) return Future<void>.value();
    final inFlight = _configLoad;
    if (inFlight != null) return inFlight;
    final generation = ++_configGeneration;
    final wasLoaded = _configLoaded;
    if (wasLoaded) {
      _configLoaded = false;
    }
    final future = _loadConfig(generation);
    _configLoad = future;
    if (wasLoaded) notifyListeners();
    return future.whenComplete(() {
      if (identical(_configLoad, future)) _configLoad = null;
    });
  }

  Future<void> _loadConfig(int generation) async {
    // A transfer left unverified by a previous run is resumed before anything
    // reads the promotion state, so the UI never offers to pay a second time.
    await restorePendingKub8Payment();
    try {
      final config = await _api.getPromotionConfig();
      if (generation != _configGeneration) return;
      _config = config;
      _configLoaded = true;
      notifyListeners();
    } catch (e) {
      // Config is advisory; the backend still enforces every rule. Keep the defaults.
      if (generation != _configGeneration) return;
      _configLoaded = false;
      notifyListeners();
      AppConfig.debugPrint('PromotionProvider.loadConfig failed: $e');
    }
  }

  Future<void> loadRateCards(
    PromotionEntityType entityType, {
    bool force = false,
  }) async {
    if (_rateCardsLoading) return;
    if (!force && (_rateCardsByType[entityType]?.isNotEmpty ?? false)) {
      return;
    }

    _rateCardsLoading = true;
    _error = null;
    notifyListeners();
    try {
      final rateCards =
          await _api.getPromotionRateCards(entityType: entityType);
      _rateCardsByType[entityType] = rateCards;
    } catch (e) {
      _error = e.toString();
      rethrow;
    } finally {
      _rateCardsLoading = false;
      notifyListeners();
    }
  }

  Future<SlotAvailability?> checkSlotAvailability({
    required String rateCardId,
    DateTime? startDate,
    DateTime? endDate,
  }) async {
    final generation = ++_availabilityGeneration;
    _availabilityInFlight += 1;
    notifyListeners();
    try {
      final availability = await _api.getSlotAvailability(
        rateCardId: rateCardId,
        startDate: startDate,
        endDate: endDate,
      );
      if (generation != _availabilityGeneration) {
        // A newer availability request has been issued; this response is stale.
        return null;
      }
      _currentSlotAvailability = availability;
      return availability;
    } catch (e) {
      if (generation == _availabilityGeneration) {
        _error = e.toString();
      }
      rethrow;
    } finally {
      _availabilityInFlight -= 1;
      notifyListeners();
    }
  }

  Future<AlternativeDatesResponse?> getAlternativeDates({
    required String rateCardId,
    required int slotIndex,
    required DateTime startDate,
    required int durationDays,
  }) async {
    final generation = ++_alternativesGeneration;
    try {
      final alternatives = await _api.getAlternativeDates(
        rateCardId: rateCardId,
        slotIndex: slotIndex,
        startDate: startDate,
        durationDays: durationDays,
      );
      if (generation != _alternativesGeneration) return null;
      _currentAlternatives = alternatives;
      notifyListeners();
      return alternatives;
    } catch (e) {
      if (generation == _alternativesGeneration) {
        _error = e.toString();
      }
      rethrow;
    }
  }

  /// Request an immutable quote for the current selection.
  ///
  /// Returns null when a newer quote request superseded this one, in which case the caller must
  /// not treat the result as current.
  Future<PriceQuote?> requestQuote({
    required String rateCardId,
    required int durationDays,
    required PromotionEntityType entityType,
    required String targetEntityId,
    int? slotIndex,
    DateTime? startDate,
  }) async {
    final generation = ++_quoteGeneration;
    _quoteInFlight += 1;
    // A quote in flight invalidates whatever was shown before, so the UI cannot submit an
    // amount that no longer matches the selection.
    _currentQuote = null;
    _error = null;
    notifyListeners();
    try {
      final quote = await _api.calculatePriceQuote(
        rateCardId: rateCardId,
        durationDays: durationDays,
        entityType: entityType,
        targetEntityId: targetEntityId,
        slotIndex: slotIndex,
        startDate: startDate,
      );
      if (generation != _quoteGeneration) {
        // A newer request won. Discard this response rather than showing a stale price.
        return null;
      }
      _currentQuote = quote;
      return quote;
    } catch (e) {
      if (generation == _quoteGeneration) {
        _error = e.toString();
        _currentQuote = null;
      }
      rethrow;
    } finally {
      _quoteInFlight -= 1;
      notifyListeners();
    }
  }

  /// Invalidate the current quote because the selection changed.
  void invalidateQuote() {
    _quoteGeneration += 1;
    _currentQuote = null;
    notifyListeners();
  }

  void clearQuote() {
    _quoteGeneration += 1;
    _availabilityGeneration += 1;
    _alternativesGeneration += 1;
    _currentQuote = null;
    _currentSlotAvailability = null;
    _currentAlternatives = null;
    // Settlement survives closing the quote UI: after a signature exists, the
    // only safe retry is backend verification of that exact transaction.
    notifyListeners();
  }

  Future<CancellationResult> cancelRequest(String requestId) async {
    if (_cancelling) {
      throw Exception('Already processing a cancellation');
    }
    _cancelling = true;
    _error = null;
    notifyListeners();
    try {
      final result = await _api.cancelPromotionRequest(requestId: requestId);
      if (result.cancelled) {
        final index = _myRequests.indexWhere((r) => r.id == requestId);
        if (index >= 0) {
          _myRequests.removeAt(index);
        }
      }
      return result;
    } catch (e) {
      _error = e.toString();
      rethrow;
    } finally {
      _cancelling = false;
      notifyListeners();
    }
  }

  Future<void> loadMyRequests({bool force = false}) {
    final accountKey = AccountIdentity.accountKey;
    if (_requestsAccountKey != accountKey) {
      _handleRequestAccountChanged();
    }
    if (accountKey.isEmpty) return Future<void>.value();
    if (_requestsLoading) {
      return _requestsLoadFuture ?? Future<void>.value();
    }
    if (!force && _requestsLoaded) return Future<void>.value();

    final generation = ++_requestsGeneration;
    _requestsAccountKey = accountKey;
    _requestsLoading = true;
    _requestsLoaded = false;
    _myRequests.clear();
    _error = null;
    notifyListeners();

    final future = _readMyRequests(
      generation: generation,
      accountKey: accountKey,
    );
    _requestsLoadFuture = future;
    return future;
  }

  Future<void> _readMyRequests({
    required int generation,
    required String accountKey,
  }) async {
    try {
      final requests = await _api.getMyPromotionRequests();
      if (!_isCurrentRequestsRead(generation, accountKey)) return;
      _myRequests
        ..clear()
        ..addAll(requests);
      _requestsLoaded = true;
    } catch (e) {
      if (!_isCurrentRequestsRead(generation, accountKey)) return;
      _myRequests.clear();
      _requestsLoaded = false;
      _error = e.toString();
      rethrow;
    } finally {
      if (_isCurrentRequestsRead(generation, accountKey)) {
        _requestsLoading = false;
        _requestsLoadFuture = null;
        notifyListeners();
      }
    }
  }

  bool _isCurrentRequestsRead(
    int generation,
    String accountKey,
  ) =>
      generation == _requestsGeneration &&
      accountKey == _requestsAccountKey &&
      accountKey == AccountIdentity.accountKey;

  void _handleRequestAccountChanged() {
    final nextAccountKey = AccountIdentity.accountKey;
    if (nextAccountKey == _requestsAccountKey) return;
    _requestsAccountKey = nextAccountKey;
    _requestsGeneration++;
    _requestsLoadFuture = null;
    _requestsLoading = false;
    _requestsLoaded = false;
    _myRequests.clear();
    notifyListeners();
  }

  /// Puts an answered request first, unless another account has signed in since
  /// it was sent.
  void _keepRequest(PromotionRequest request, String accountKey) {
    if (accountKey != AccountIdentity.accountKey) return;
    _myRequests
      ..removeWhere((r) => r.id == request.id)
      ..insert(0, request);
  }

  /// Submit the accepted quote.
  ///
  /// [idempotencyKey] must stay stable across retries of the same user action so a lost
  /// response cannot create a second promotion request.
  Future<PromotionRequestSubmission?> submitPromotionRequest({
    required String quoteId,
    required PromotionPaymentMethod paymentMethod,
    required String idempotencyKey,
    String? walletAddress,
  }) async {
    if (_submitting) return null;
    final accountKey = AccountIdentity.accountKey;
    _submitting = true;
    _error = null;
    notifyListeners();
    try {
      final submission = await _api.createPromotionRequest(
        quoteId: quoteId,
        paymentMethod: paymentMethod,
        idempotencyKey: idempotencyKey,
        walletAddress: walletAddress,
      );
      _keepRequest(submission.request, accountKey);
      return submission;
    } catch (e) {
      _error = e.toString();
      rethrow;
    } finally {
      _submitting = false;
      notifyListeners();
    }
  }

  /// Sign and settle a KUB8 promotion payment.
  ///
  /// The wallet signs the exact raw amount the backend issued. If the response to verification
  /// is lost, the signature is retained so the caller can retry verification instead of signing
  /// a second transfer.
  Future<Kub8PaymentOutcome> payPromotionWithKub8({
    required PromotionRequestSubmission submission,
    required Kub8TransferSigner signer,
    String? walletAddress,
  }) async {
    final payment = submission.kub8Payment;
    if (payment == null) {
      return const Kub8PaymentOutcome(
        stage: Kub8PaymentStage.failed,
        message: 'This promotion has no KUB8 payment instruction.',
      );
    }

    final requestId = submission.request.id;
    final account = AccountIdentity.accountKey;
    final network = payment.cluster.trim().toLowerCase();
    final payer = (account, walletAddress, network);
    if (walletAddress != null && !_restored) {
      await restorePendingKub8Payment();
      if (!_restored || account != AccountIdentity.accountKey) {
        return const Kub8PaymentOutcome(stage: Kub8PaymentStage.failed);
      }
    }
    final pending = pendingKub8For(walletAddress, network);
    if (pending != null) {
      return Kub8PaymentOutcome(
          stage: Kub8PaymentStage.submitted, signature: pending.signature);
    }
    if (_payments.containsKey(requestId) || !_signing.add(payer)) {
      return const Kub8PaymentOutcome(stage: Kub8PaymentStage.failed);
    }
    _setKub8Stage(Kub8PaymentStage.awaitingWalletApproval);

    _Payment recordFor(String id) => (
          requestId: requestId,
          signature: id,
          account: account,
          wallet: walletAddress,
          network: network,
        );
    _Payment? prepared;
    var uncertain = false;
    String signature;
    try {
      signature = await SolanaWalletService.trackSignedPayment(
        () => signer(
          mintAddress: payment.mintAddress,
          destinationOwner: payment.destinationOwner,
          rawAmount: payment.amountRaw,
          decimals: payment.decimals,
        ),
        (id) async {
          final record = recordFor(id);
          prepared = record;
          await _rememberPendingKub8Payment(record, beforeSend: true);
        },
      );
    } on SolanaSubmissionUnknown catch (unknown) {
      uncertain = true;
      signature = unknown.signature ?? '';
    } catch (e) {
      if (prepared case final record?) await _forgetPendingKub8Payment(record);
      _setKub8Stage(Kub8PaymentStage.failed);
      return Kub8PaymentOutcome(
        stage: Kub8PaymentStage.failed,
        message: e.toString(),
      );
    } finally {
      _signing.remove(payer);
    }

    // Keep an ambiguous response on the same verification-only path.
    final record = recordFor(signature);
    _payments[requestId] = record;
    if (prepared != record) await _rememberPendingKub8Payment(record);
    _setKub8Stage(Kub8PaymentStage.submitted);
    if (uncertain ||
        (walletAddress != null && account != AccountIdentity.accountKey)) {
      return Kub8PaymentOutcome(
          stage: Kub8PaymentStage.submitted, signature: signature);
    }

    return verifyPendingKub8Payment(
      requestId: requestId,
      signature: signature,
      walletAddress: walletAddress,
    );
  }

  /// Ask the backend to verify a submitted transfer. Safe to call repeatedly.
  Future<Kub8PaymentOutcome> verifyPendingKub8Payment({
    required String requestId,
    required String signature,
    String? walletAddress,
  }) async {
    // A record from an earlier run is found first, so that a confirmed payment
    // also clears it.
    if (!_restored) await restorePendingKub8Payment();
    final pending = _payments[requestId];
    if (signature.isEmpty ||
        (pending != null && pending.signature != signature) ||
        (pending != null &&
            pending.wallet != null &&
            (pending.wallet != walletAddress ||
                pending.account != AccountIdentity.accountKey))) {
      return const Kub8PaymentOutcome(stage: Kub8PaymentStage.submitted);
    }
    final accountKey = pending?.account ?? AccountIdentity.accountKey;
    _setKub8Stage(Kub8PaymentStage.verifying);
    try {
      final request = await _api.attachPromotionKub8Payment(
        requestId: requestId,
        signature: signature,
        walletAddress: walletAddress,
      );
      _keepRequest(request, accountKey);
      if (pending != null && _payments[requestId] == pending) {
        _payments.remove(requestId);
        unawaited(_forgetPendingKub8Payment(pending));
      }
      _setKub8Stage(Kub8PaymentStage.confirmed);
      return Kub8PaymentOutcome(
        stage: Kub8PaymentStage.confirmed,
        request: request,
        signature: signature,
      );
    } on PromotionPaymentPendingException catch (e) {
      // Still confirming. The signature is kept so the user retries verification rather than
      // paying again.
      _setKub8Stage(Kub8PaymentStage.submitted);
      return Kub8PaymentOutcome(
        stage: Kub8PaymentStage.submitted,
        signature: signature,
        message: e.message,
      );
    } catch (e) {
      _error = e.toString();
      // A signature already exists. Even an ordinary network/server failure
      // must remain verification-retryable; returning to a failed signing
      // state could charge the wallet a second time.
      _setKub8Stage(Kub8PaymentStage.submitted);
      return Kub8PaymentOutcome(
        stage: Kub8PaymentStage.submitted,
        signature: signature,
        message: e.toString(),
      );
    }
  }

  void _setKub8Stage(Kub8PaymentStage stage) {
    _kub8Stage = stage;
    notifyListeners();
  }

  @override
  void dispose() {
    AccountIdentity.removeListener(_handleRequestAccountChanged);
    _requestsGeneration++;
    _homeRailsGeneration++;
    super.dispose();
  }

  Future<void> loadHomeRails({
    String locale = 'en',
    bool force = false,
  }) {
    final requestedLocale = locale.trim().toLowerCase();
    if (!force && _featuredLoading && _homeRailsLoadLocale == requestedLocale) {
      return _homeRailsLoad ?? Future<void>.value();
    }
    if (!force &&
        _homeRailsReadComplete &&
        _homeOpeningLocale == requestedLocale) {
      return Future<void>.value();
    }
    final generation = ++_homeRailsGeneration;
    if (_homeOpeningLocale != requestedLocale) {
      _homeOpening = null;
    }
    _homeOpeningLocale = requestedLocale;
    _homeRailsReadComplete = false;
    _featuredLoading = true;
    _homeRailsLoadLocale = requestedLocale;
    _homeError = null;
    notifyListeners();
    final future = _readHomeRails(
      locale: requestedLocale,
      generation: generation,
    );
    _homeRailsLoad = future;
    return future;
  }

  Future<void> _readHomeRails({
    required String locale,
    required int generation,
  }) async {
    try {
      final response = await _api.getPublicHomeRails(locale: locale);
      if (generation != _homeRailsGeneration) return;
      _homeRails = response.rails;
      _homeOpening = response.opening;
      _lastFeaturedLocale = locale;
      _homeOpeningLocale = locale;
      _homeRailsReadComplete = true;
      _homeRailsRevision++;
      _homeError = null;
    } catch (e) {
      if (generation == _homeRailsGeneration) _homeError = e.toString();
    } finally {
      if (generation == _homeRailsGeneration) {
        _featuredLoading = false;
        _homeRailsAnsweredLocale = locale;
        _homeRailsLoad = null;
        _homeRailsLoadLocale = '';
        notifyListeners();
      }
    }
  }
}
