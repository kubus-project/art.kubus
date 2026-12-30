import 'dart:async';

import 'package:flutter/foundation.dart';

import '../models/attestation.dart';
import '../services/account_identity.dart';
import 'profile_provider.dart';
import '../services/backend_api_service.dart';

class AttestationProvider extends ChangeNotifier {
  AttestationProvider({BackendApiService? api})
      : _api = api ?? BackendApiService() {
    AccountIdentity.addListener(_clear);
  }

  final BackendApiService _api;
  int _requestEpoch = 0;

  void _clear() {
    // An answer still on its way belongs to whoever asked before.
    _requestEpoch += 1;
    _attestations = const <UnifiedAttestation>[];
    _lastError = null;
    _isLoading = false;
    _lastLoadedAt = null;
    if (hasListeners) notifyListeners();
  }

  // The owner of "who is signed in", and the wallet handed in with it. The
  // wallet is kept only to reset per-account state when it changes.
  ProfileProvider? _identityOwner;
  String? _walletAddress;
  bool _isLoading = false;
  String? _lastError;
  DateTime? _lastLoadedAt;
  List<UnifiedAttestation> _attestations = const <UnifiedAttestation>[];

  static const Duration _cacheTtl = Duration(minutes: 3);

  bool get isLoading => _isLoading;
  String? get lastError => _lastError;
  DateTime? get lastLoadedAt => _lastLoadedAt;
  List<UnifiedAttestation> get attestations => _attestations;

  int get totalCount => _attestations.length;

  int countByType(AttestationType type) {
    return _attestations.where((entry) => entry.type == type).length;
  }

  int get mintedCount {
    return _attestations
        .where((entry) => entry.mint.status.toLowerCase() == 'minted')
        .length;
  }

  void bindAuthContext({
    required ProfileProvider identityOwner,
    required String? walletAddress,
  }) {
    _identityOwner = identityOwner;
    final isSignedIn = identityOwner.isSignedIn;
    final normalizedWallet = (walletAddress ?? '').trim();
    final walletChanged = (_walletAddress ?? '') != normalizedWallet;

    _walletAddress = normalizedWallet;

    if (!isSignedIn || normalizedWallet.isEmpty) {
      if (_attestations.isNotEmpty || _lastError != null || _isLoading) {
        _clear();
      }
      return;
    }

    // Signing out empties the list above, so a new sign-in refreshes here.
    if (walletChanged || _attestations.isEmpty) {
      if (walletChanged) {
        _requestEpoch += 1;
        _isLoading = false;
      }
      unawaited(refresh(force: true));
    }
  }

  Future<void> refresh({bool force = false}) async {
    if (!(_identityOwner?.isSignedIn ?? false)) return;
    final wallet = (_walletAddress ?? '').trim();
    if (wallet.isEmpty) return;
    if (_isLoading) return;

    final lastLoadedAt = _lastLoadedAt;
    if (!force && lastLoadedAt != null) {
      final age = DateTime.now().difference(lastLoadedAt);
      if (age < _cacheTtl) {
        return;
      }
    }

    final requestEpoch = _requestEpoch;
    _isLoading = true;
    _lastError = null;
    if (hasListeners) notifyListeners();

    try {
      final items = await _api.attestations.listMyAttestations(
        limit: 100,
        walletAddress: wallet,
      );
      if (requestEpoch != _requestEpoch) return;
      items.sort((a, b) {
        final left = a.issuedAt ?? DateTime.fromMillisecondsSinceEpoch(0);
        final right = b.issuedAt ?? DateTime.fromMillisecondsSinceEpoch(0);
        return right.compareTo(left);
      });
      _attestations = List<UnifiedAttestation>.unmodifiable(items);
      _lastLoadedAt = DateTime.now();
    } catch (e) {
      if (requestEpoch != _requestEpoch) return;
      _lastError = e.toString();
      _attestations = const <UnifiedAttestation>[];
    } finally {
      if (requestEpoch == _requestEpoch) {
        _isLoading = false;
        if (hasListeners) notifyListeners();
      }
    }
  }

  @override
  void dispose() {
    AccountIdentity.removeListener(_clear);
    super.dispose();
  }
}
