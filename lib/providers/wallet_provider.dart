import 'dart:async';
import 'dart:convert';
import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:local_auth/local_auth.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:kubus_web3_runtime/solana.dart' show Ed25519HDKeyPair;
import '../models/wallet.dart';
import '../models/swap_quote.dart';
import '../services/encrypted_wallet_backup_service.dart';
import '../services/browser_solana_wallet_service.dart';
import '../services/external_wallet_signer_service.dart';
import '../services/solana_wallet_service.dart';
import '../services/backend_api_service.dart';
import '../services/stats_api_service.dart';
import '../services/pin_hashing.dart';
import '../services/security/pin_auth_service.dart';
import '../services/solana_walletconnect_service.dart';
import '../services/user_service.dart';
import '../services/account_identity.dart';
import '../services/account_cache_store.dart';
import '../services/wallet_backup_passkey_service.dart';
import '../services/wallet_passkey_crypto_service.dart';
import '../config/config.dart';
import '../config/api_keys.dart';
import '../utils/kubus_failure.dart';
import '../utils/wallet_utils.dart';
import '../utils/token_amounts.dart';
import '../utils/wallet_transfer.dart';
import '../services/auth/two_factor_required.dart';

enum BiometricAuthOutcome {
  success,
  failed,
  cancelled,
  notAvailable,
  lockedOut,
  permanentlyLockedOut,
  error,
}

enum WalletSessionPhase {
  idle,
  restoring,
  ready,
  error,
}

/// Transient, non-sensitive progress for linking a wallet to an account.
enum WalletAccountLinkPhase {
  unknown,
  inProgress,
  failed,
}

/// What this device can do with a wallet. Wallet facts only: who is signed in
/// is the profile provider's answer, never this one's, so "no wallet" is a
/// single state here and callers that word it differently ask the owner.
enum WalletAuthorityState {
  noWallet,
  walletReadOnly,
  localSignerReady,
  externalWalletReady,
  encryptedBackupAvailableSignerMissing,
  recoveryNeeded,
}

enum WalletSignerSource {
  none,
  local,
  external,
}

class LocalSecurityCleanupPendingException implements Exception {
  const LocalSecurityCleanupPendingException();
}

class WalletAuthoritySnapshot {
  const WalletAuthoritySnapshot({
    required this.state,
    required this.signerSource,
    this.accountRole = 'user',
    required this.walletAddress,
    required this.hasLocalSigner,
    required this.hasExternalSigner,
    required this.externalWalletConnected,
    required this.externalWalletName,
    required this.hasEncryptedBackup,
    required this.encryptedBackupStatusKnown,
    required this.hasPasskeyProtection,
    required this.mnemonicBackupRequired,
    required this.recoveryNeeded,
  });

  final WalletAuthorityState state;
  final WalletSignerSource signerSource;

  /// A claim of the live credential, read for capability checks (admin,
  /// moderator). Not identity, and not a signed-in answer.
  final String accountRole;
  final String? walletAddress;
  final bool hasLocalSigner;
  final bool hasExternalSigner;
  final bool externalWalletConnected;
  final String? externalWalletName;
  final bool hasEncryptedBackup;
  final bool encryptedBackupStatusKnown;
  final bool hasPasskeyProtection;
  final bool mnemonicBackupRequired;
  final bool recoveryNeeded;

  bool get hasWalletIdentity => (walletAddress ?? '').trim().isNotEmpty;
  bool get canReadWallet => hasWalletIdentity;
  bool get canTransact =>
      hasWalletIdentity && (hasLocalSigner || hasExternalSigner);
  bool get canRestoreFromEncryptedBackup =>
      hasWalletIdentity && !canTransact && hasEncryptedBackup;
  bool get isReadOnlyWallet => hasWalletIdentity && !canTransact;
}

class WalletPasskeyRecoveryStatus {
  const WalletPasskeyRecoveryStatus({
    required this.walletAddress,
    required this.exists,
    required this.prfSupported,
    required this.credentialCount,
    required this.prfCredentialCount,
    this.lastUsedAt,
  });

  final String walletAddress;
  final bool exists;
  final bool prfSupported;
  final int credentialCount;
  final int prfCredentialCount;
  final DateTime? lastUsedAt;

  factory WalletPasskeyRecoveryStatus.fromJson(Map<String, dynamic> json) {
    DateTime? parseDate(Object? raw) {
      final value = (raw ?? '').toString().trim();
      if (value.isEmpty) return null;
      return DateTime.tryParse(value)?.toLocal();
    }

    int parseInt(Object? raw) {
      if (raw is num) return raw.toInt();
      return int.tryParse((raw ?? '').toString()) ?? 0;
    }

    return WalletPasskeyRecoveryStatus(
      walletAddress: (json['walletAddress'] ?? json['wallet_address'] ?? '')
          .toString()
          .trim(),
      exists: json['exists'] == true,
      prfSupported:
          json['prfSupported'] == true || json['prf_supported'] == true,
      credentialCount:
          parseInt(json['credentialCount'] ?? json['credential_count']),
      prfCredentialCount:
          parseInt(json['prfCredentialCount'] ?? json['prf_credential_count']),
      lastUsedAt: parseDate(json['lastUsedAt'] ?? json['last_used_at']),
    );
  }
}

/// Whether deleting the phrase stored on this device could lose its wallet.
class CachedMnemonicDeletionRisk {
  const CachedMnemonicDeletionRisk({
    required this.mayBeLost,
    this.walletAddress = '',
  });

  final bool mayBeLost;

  /// Empty when the phrase could not be read.
  final String walletAddress;
}

/// The phrase stored on this device and the wallet it opens.
class StoredRecoveryPhrase {
  const StoredRecoveryPhrase({
    required this.phrase,
    required this.walletAddress,
    this.ofAnotherAccount = false,
  });

  final String phrase;

  /// Empty when no wallet can be derived from the phrase.
  final String walletAddress;

  /// The wallet is known not to be the signed-in account's own.
  final bool ofAnotherAccount;
}

class WalletRecoveryPhraseWalletMismatchException implements Exception {
  const WalletRecoveryPhraseWalletMismatchException(this.walletAddress);

  final String walletAddress;
}

class WalletRecoveryPhraseStorageException implements Exception {
  const WalletRecoveryPhraseStorageException();
}

/// The device's one place for a phrase holds one that is not known to be saved.
class UnsavedRecoveryPhraseException extends StateError {
  UnsavedRecoveryPhraseException()
      : super('A recovery phrase is still pending.');
}

enum ManagedWalletReconnectOutcome {
  signerRestored,
  readOnlyRefreshed,
  manualConnectRequired,
  noWalletIdentity,
  failed,
}

void _walletLog(String message) {
  if (!kDebugMode) return;
  AppConfig.debugPrint('WalletProvider: $message');
}

final class _MnemonicCacheSnapshot {
  const _MnemonicCacheSnapshot({
    required this.phrase,
    required this.timestamp,
  });

  final String? phrase;
  final String? timestamp;
}

final class _WalletImportRollbackSnapshot {
  const _WalletImportRollbackSnapshot({
    required this.address,
    required this.signer,
    required this.cachedDerivedCandidate,
    required this.wallet,
    required this.tokens,
    required this.transactions,
    required this.isLoading,
    required this.sessionPhase,
    required this.lastError,
    required this.loadedKey,
    required this.loadedAt,
    required this.unreadKey,
    required this.externalSignerAddress,
    required this.externalSignerName,
    required this.backupDefinition,
    required this.backupRecoveryInProgress,
    required this.backupError,
    required this.backupStatusKnown,
    required this.mnemonicBackupRequired,
    required this.mnemonicCache,
    required this.identityPreferences,
    required this.preferredWalletAddress,
  });

  final String? address;
  final SolanaWalletSignerSnapshot signer;
  final DerivedKeyPairResult? cachedDerivedCandidate;
  final Wallet? wallet;
  final List<Token> tokens;
  final List<WalletTransaction> transactions;
  final bool isLoading;
  final WalletSessionPhase sessionPhase;
  final String? lastError;
  final String? loadedKey;
  final DateTime? loadedAt;
  final String? unreadKey;
  final String? externalSignerAddress;
  final String? externalSignerName;
  final EncryptedWalletBackupDefinition? backupDefinition;
  final bool backupRecoveryInProgress;
  final String? backupError;
  final bool backupStatusKnown;
  final bool mnemonicBackupRequired;

  /// Null for a read-only identity: it never touches the stored phrase, so
  /// taking it back must not write one either.
  final _MnemonicCacheSnapshot? mnemonicCache;
  final Map<String, Object> identityPreferences;
  final String? preferredWalletAddress;
}

class WalletProvider extends ChangeNotifier {
  static const String localSecurityPurgeOwedKey =
      'local_security_purge_owed_v1';
  static const Set<String> localSecurityPreferenceKeys = <String>{
    'requirePin',
    'biometricAuth',
    'useBiometricsOnUnlock',
    'biometricsDeclined',
    'autoLockSeconds',
    'autoLockTime',
    'lock_timeout_seconds',
  };

  static const Duration _secureStorageOpTimeout = Duration(milliseconds: 800);

  /// The last queued storage change; null while none runs.
  static Future<void>? _mnemonicStorageMutationTail;

  /// The phrase secure storage is meant to hold. Null means either "meant to
  /// be gone" or, after a start, "not read yet". Only the durable purge mark
  /// tells the two apart, so nothing is deleted without that mark.
  static String? _desiredCachedMnemonic;
  static final Set<Future<void>> _pendingMnemonicMutations = <Future<void>>{};

  static Future<T> _withMnemonicStorageMutation<T>(
    Future<T> Function() operation,
  ) async {
    final previous = _mnemonicStorageMutationTail;
    final release = Completer<void>();
    final turn = release.future;
    _mnemonicStorageMutationTail = turn;
    try {
      if (previous != null) await previous;
      return await operation();
    } finally {
      if (!release.isCompleted) release.complete();
      if (identical(_mnemonicStorageMutationTail, turn)) {
        _mnemonicStorageMutationTail = null;
      }
    }
  }

  @visibleForTesting
  static Future<T> runMnemonicStorageMutationForTesting<T>(
    Future<T> Function() operation,
  ) =>
      _withMnemonicStorageMutation(operation);

  @visibleForTesting
  static void resetMnemonicCacheIntentForTesting() {
    _desiredCachedMnemonic = null;
    _pendingMnemonicMutations.clear();
  }

  /// Storage calls that outlived their time limit and have not settled yet.
  @visibleForTesting
  static int get lateMnemonicWritesForTesting =>
      _pendingMnemonicMutations.length;

  final SolanaWalletService? _solanaWalletService;
  final BackendApiService _apiService = BackendApiService();
  final FlutterSecureStorage _secureStorage = const FlutterSecureStorage();
  final LocalAuthentication _localAuth = LocalAuthentication();
  final EncryptedWalletBackupService? _encryptedWalletBackupService =
      AppConfig.web3Enabled ? EncryptedWalletBackupService() : null;
  final WalletPasskeyCryptoService _walletPasskeyCryptoService =
      WalletPasskeyCryptoService();
  final PinAuthService? _pinAuthForTesting;
  late final PinAuthService _pinAuth = _pinAuthForTesting ??
      PinAuthService(store: SecureStoragePinStore(_secureStorage));
  // Cached mnemonic import retry
  Timer? _importRetryTimer;
  // Bumped whenever a scheduled retry is superseded, cancelled or succeeds,
  // so a callback already past its timer cannot import after that.
  int _importRetryGeneration = 0;
  int _importRetryAttempts = 0;
  static const int _maxImportRetryAttempts = 3;
  static const Duration _baseImportRetryDelay = Duration(seconds: 5);

  Wallet? _wallet;
  List<Token> _tokens = [];
  List<WalletTransaction> _transactions = [];
  final Map<String, WalletTransaction> _transactionOverridesBySignature = {};
  bool _isLoading = false;
  bool _isBalanceVisible = true;
  String? _currentWalletAddress;
  bool _sessionWalletAuthorityBlocked = false;
  WalletSessionPhase _sessionPhase = WalletSessionPhase.idle;
  WalletAccountLinkPhase _accountLinkPhase = WalletAccountLinkPhase.unknown;
  int _accountLinkGeneration = 0;
  String? _lastError;
  DerivedKeyPairResult? _cachedDerivedCandidate;
  Completer<void>? _initializeCompleter;
  Future<ManagedWalletReconnectOutcome>? _managedReconnectInFlight;
  EncryptedWalletBackupDefinition? _encryptedWalletBackupDefinition;
  List<WalletBackupPasskeyDefinition> _walletRecoveryPasskeys = const [];
  String? _walletRecoveryPasskeyWallet;
  Object? _walletRecoveryPasskeyError;
  bool _walletRecoveryPasskeyLoading = false;
  int _walletRecoveryPasskeyRequestEpoch = 0;
  bool _encryptedWalletBackupLoading = false;
  int _encryptedWalletBackupRequest = 0;
  final Map<String, Set<int>> _encryptedBackupRefreshesByWallet =
      <String, Set<int>>{};
  // The newest request whose answer is on the screen: an older one that ends
  // later says nothing, an older one that ends first is better than none.
  int _encryptedWalletBackupSettled = 0;
  bool _walletBackupRecoveryInProgress = false;
  String? _encryptedWalletBackupError;
  bool _encryptedWalletBackupStatusKnown = false;
  bool _mnemonicBackupRequiredForAuthority = false;
  bool _recoveryPhraseStorageFailed = false;
  String? _externalSignerAddress;
  String? _externalSignerName;
  VoidCallback? _externalSignerInvalidationListener;
  BackendWalletFeeSplitterConfigDto? _walletFeeSplitterConfigCache;
  DateTime? _walletFeeSplitterConfigFetchedAt;
  static const Duration _walletFeeSplitterConfigCacheTtl = Duration(minutes: 5);

  // Wallet-side reward figure from the stats snapshot. Account profile and
  // counters are not kept here: the profile provider owns them.
  double _achievementTokenTotal = 0.0; // totalTokens from achievement stats

  double get achievementTokenTotal => _achievementTokenTotal;
  WalletSessionPhase get sessionPhase => _sessionPhase;
  WalletAccountLinkPhase get accountLinkPhase => _accountLinkPhase;
  String? get lastError => _lastError;
  bool get recoveryPhraseStorageFailed => _recoveryPhraseStorageFailed;

  bool get walletOperationsAvailable =>
      AppConfig.web3Enabled && _solanaWalletService != null;

  bool _reportWalletUnavailable() {
    if (walletOperationsAvailable) return false;
    const message = 'Wallet is unavailable in this build.';
    _lastError = message;
    _encryptedWalletBackupError = message;
    notifyListeners();
    return true;
  }

  SolanaWalletService? _walletServiceForOperation() {
    if (!walletOperationsAvailable) {
      _reportWalletUnavailable();
      return null;
    }
    return _solanaWalletService;
  }

  /// Begins an observable link attempt without retaining credentials or
  /// wallet data in the presentation state.
  int beginAccountWalletLink() {
    _accountLinkGeneration += 1;
    _accountLinkPhase = WalletAccountLinkPhase.inProgress;
    notifyListeners();
    return _accountLinkGeneration;
  }

  bool isAccountWalletLinkAttemptCurrent(int generation) =>
      generation == _accountLinkGeneration &&
      _accountLinkPhase == WalletAccountLinkPhase.inProgress;

  void completeAccountWalletLink(int generation) {
    if (generation != _accountLinkGeneration) return;
    _accountLinkPhase = WalletAccountLinkPhase.unknown;
    notifyListeners();
  }

  void failAccountWalletLink(int generation) {
    if (generation != _accountLinkGeneration) return;
    _accountLinkPhase = WalletAccountLinkPhase.failed;
    notifyListeners();
  }

  void _resetAccountWalletLinkPhase() {
    _accountLinkGeneration += 1;
    _accountLinkPhase = WalletAccountLinkPhase.unknown;
  }

  WalletProvider({
    SolanaWalletService? solanaWalletService,
    bool deferInit = false,
    @visibleForTesting PinAuthService? pinAuthService,
  })  : _solanaWalletService = solanaWalletService ??
            (AppConfig.web3Enabled ? SolanaWalletService() : null),
        _pinAuthForTesting = pinAuthService {
    AccountIdentity.addListener(_forgetSecondStep);
    AccountIdentity.addAnotherAccountListener(_holdWalletOfEarlierAccount);
    if (!deferInit) {
      unawaited(initialize());
    }
  }

  /// Idempotent async initialization. Safe to call multiple times.
  Future<void> initialize() {
    final existing = _initializeCompleter;
    if (existing != null) return existing.future;

    final completer = Completer<void>();
    _initializeCompleter = completer;

    () async {
      try {
        await _init();
      } catch (e) {
        if (kDebugMode) {
          debugPrint('WalletProvider.initialize failed: $e');
        }
      } finally {
        if (!completer.isCompleted) completer.complete();
      }
    }();

    return completer.future;
  }

  @visibleForTesting
  void setCurrentWalletAddressForTesting(String? address) {
    final next = (address ?? '').trim();
    _currentWalletAddress = next.isEmpty ? null : next;
    _sessionWalletAuthorityBlocked = false;
    _sessionPhase = WalletSessionPhase.ready;
    notifyListeners();
  }

  @visibleForTesting
  void setEncryptedWalletBackupDefinitionForTesting(
    EncryptedWalletBackupDefinition? definition,
  ) {
    _setEncryptedWalletBackupDefinition(definition);
    notifyListeners();
  }

  @visibleForTesting
  void setEncryptedWalletBackupStatusKnownForTesting(bool known) {
    _encryptedWalletBackupStatusKnown = known;
    notifyListeners();
  }

  Future<void> _init() async {
    _sessionPhase = WalletSessionPhase.restoring;
    _lastError = null;
    if (!walletOperationsAvailable) {
      // Account auth and profile identity are restored by BackendApiService
      // and ProfileProvider. Store startup does not restore a wallet or key.
      _sessionPhase = WalletSessionPhase.ready;
      return;
    }
    await _applyRequiredSolanaNetwork();
    await _loadCachedWallet();
    // If a cached wallet was not loaded, proceed to load data normally
    if (_currentWalletAddress == null) {
      await _loadData();
    }
    _sessionPhase = WalletSessionPhase.ready;
  }

  Future<void> _applyRequiredSolanaNetwork() async {
    if (!walletOperationsAvailable) return;
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString('networkSelection', ApiKeys.defaultSolanaNetwork);
      await prefs.remove(ApiKeys.retiredSolanaNetworkPreferenceKey);
      _solanaWalletService!.switchNetwork(ApiKeys.defaultSolanaNetwork);
    } catch (e) {
      if (kDebugMode) {
        debugPrint('WalletProvider: failed to apply the required network: $e');
      }
    }
  }

  Future<bool> canUseBiometrics() async {
    try {
      final isSupported = await _localAuth.isDeviceSupported();
      if (!isSupported) return false;
      final canCheck = await _localAuth.canCheckBiometrics;
      final available = await _localAuth.getAvailableBiometrics();
      return canCheck || available.isNotEmpty;
    } catch (e) {
      _walletLog('biometrics check failed: $e');
      return false;
    }
  }

  Future<BiometricAuthOutcome> authenticateWithBiometricsDetailed({
    String? localizedReason,
  }) async {
    try {
      final canUse = await canUseBiometrics();
      if (!canUse) return BiometricAuthOutcome.notAvailable;

      final didAuthenticate = await _localAuth.authenticate(
        localizedReason: localizedReason ?? 'Authenticate to continue',
        biometricOnly: true,
        persistAcrossBackgrounding: true,
      );
      return didAuthenticate
          ? BiometricAuthOutcome.success
          : BiometricAuthOutcome.cancelled;
    } on LocalAuthException catch (e) {
      return _outcomeForLocalAuthCode(e.code);
    } on PlatformException catch (e) {
      final code = e.code.toLowerCase();
      if (code.contains('notavailable') || code.contains('not_available')) {
        return BiometricAuthOutcome.notAvailable;
      }
      if (code.contains('notenrolled') || code.contains('not_enrolled')) {
        return BiometricAuthOutcome.notAvailable;
      }
      if (code.contains('lockedout') || code.contains('locked_out')) {
        return BiometricAuthOutcome.lockedOut;
      }
      if (code.contains('permanentlylockedout') ||
          code.contains('permanently_locked_out')) {
        return BiometricAuthOutcome.permanentlyLockedOut;
      }
      if (code.contains('temporarylockout') ||
          code.contains('temporary_lockout') ||
          code.contains('biometriclockout')) {
        return BiometricAuthOutcome.lockedOut;
      }
      if (code.contains('usercanceled') ||
          code.contains('user_canceled') ||
          code.contains('usercancel') ||
          code.contains('user_cancel') ||
          code.contains('systemcanceled') ||
          code.contains('system_canceled') ||
          code.contains('canceled') ||
          code.contains('cancelled')) {
        return BiometricAuthOutcome.cancelled;
      }
      if (code.contains('passcode') || code.contains('fallback')) {
        return BiometricAuthOutcome.failed;
      }
      return BiometricAuthOutcome.error;
    } catch (e) {
      _walletLog('biometric auth error: $e');
      return BiometricAuthOutcome.error;
    }
  }

  /// Maps local_auth 3.x exception codes onto [BiometricAuthOutcome].
  static BiometricAuthOutcome _outcomeForLocalAuthCode(
      LocalAuthExceptionCode code) {
    switch (code) {
      case LocalAuthExceptionCode.userCanceled:
      case LocalAuthExceptionCode.systemCanceled:
      case LocalAuthExceptionCode.timeout:
        return BiometricAuthOutcome.cancelled;
      case LocalAuthExceptionCode.noBiometricsEnrolled:
      case LocalAuthExceptionCode.noBiometricHardware:
      case LocalAuthExceptionCode.noCredentialsSet:
        return BiometricAuthOutcome.notAvailable;
      case LocalAuthExceptionCode.temporaryLockout:
      case LocalAuthExceptionCode.biometricLockout:
        return BiometricAuthOutcome.lockedOut;
      case LocalAuthExceptionCode.userRequestedFallback:
        return BiometricAuthOutcome.failed;
      case LocalAuthExceptionCode.authInProgress:
      case LocalAuthExceptionCode.uiUnavailable:
      case LocalAuthExceptionCode.biometricHardwareTemporarilyUnavailable:
      case LocalAuthExceptionCode.deviceError:
      case LocalAuthExceptionCode.unknownError:
        return BiometricAuthOutcome.error;
    }
  }

  Future<bool> authenticateWithBiometrics({String? localizedReason}) async {
    final outcome = await authenticateWithBiometricsDetailed(
        localizedReason: localizedReason);
    return outcome == BiometricAuthOutcome.success;
  }

  Future<void> setPin(String pin) async {
    final accountKey = AccountIdentity.accountKey;
    try {
      final prefs = await SharedPreferences.getInstance();
      await _requireLocalSecurityCleanupComplete();
      await _pinAuth.setPin(pin, afterPersist: () async {
        if (AccountIdentity.accountKey != accountKey) {
          throw StateError('PIN setup belongs to an ended account.');
        }
        if (prefs.getBool(localSecurityPurgeOwedKey) == true) {
          if (!await prefs.remove(localSecurityPurgeOwedKey)) {
            await prefs.reload();
            throw const LocalSecurityCleanupPendingException();
          }
        }
        if (AccountIdentity.accountKey != accountKey) {
          await prefs.setBool(localSecurityPurgeOwedKey, true);
          throw StateError('PIN setup belongs to an ended account.');
        }
      });
    } catch (e) {
      _walletLog('failed to set PIN: $e');
      rethrow;
    }
  }

  Future<void> clearPin({Duration? timeout}) async {
    try {
      await _pinAuth.clearPin(timeout: timeout);
    } catch (e) {
      _walletLog('failed to clear PIN: $e');
      // The caller must know: reporting a cleared PIN that is still stored
      // would leave the UI and the lock out of step.
      rethrow;
    }
  }

  Future<bool> hasPin() async {
    try {
      return await hasPinOrThrow();
    } catch (_) {
      return false;
    }
  }

  /// Whether this device has an app PIN. A PIN retained only for an owed
  /// sign-out cleanup does not authenticate app locks or account actions.
  /// Storage read failures still throw so security decisions fail closed.
  Future<bool> hasPinOrThrow() async {
    final prefs = await SharedPreferences.getInstance();
    if (prefs.getBool(localSecurityPurgeOwedKey) == true) return false;
    return _pinAuth.hasPin();
  }

  /// Whether any PIN hash remains in storage, including one kept only to
  /// protect a recovery phrase while sign-out cleanup is owed.
  Future<bool> hasStoredPinOrThrow() => _pinAuth.hasPin();

  /// Read-only check that the stored PIN hash is the one for [pin]. It is not
  /// an attempt: it does not touch the failure counters or a running lockout.
  /// Throws when the store cannot be read.
  Future<bool> matchesStoredPin(String pin) => _pinAuth.matchesStoredPin(pin);

  Future<PinVerifyResult> verifyPinDetailed(String pin) async {
    try {
      return await _pinAuth.verifyPin(pin);
    } catch (e) {
      _walletLog('PIN verification failed: $e');
      return const PinVerifyResult(PinVerifyOutcome.error);
    }
  }

  Future<bool> verifyPin(String pin) async {
    final result = await verifyPinDetailed(pin);
    return result.isSuccess;
  }

  /// Authenticate to unlock the app (does not reveal mnemonic).
  /// Tries biometric first, then PIN if provided. Returns true when unlocked.
  Future<bool> authenticateForAppUnlock({String? pin}) async {
    try {
      final biometric = await authenticateWithBiometricsDetailed();
      var ok = biometric == BiometricAuthOutcome.success;

      if (!ok && pin != null && pin.isNotEmpty) {
        ok = (await verifyPinDetailed(pin)).isSuccess;
      }

      if (ok) {
        return true;
      }
      return false;
    } catch (e) {
      _walletLog('authenticateForAppUnlock failed: $e');
      return false;
    }
  }

  /// Returns remaining lockout seconds for PIN entry (0 if none)
  Future<int> getPinLockoutRemainingSeconds() async {
    try {
      return await _pinAuth.getLockoutRemainingSeconds();
    } catch (e) {
      return 0;
    }
  }

  bool get hasPendingPinLockoutRead => _pinAuth.hasPendingLockoutRead;

  Future<void> markLocalSecurityPurgeOwed() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(localSecurityPurgeOwedKey, true);
  }

  Future<bool> retryOwedLocalSecurityCleanup() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      if (prefs.getBool(localSecurityPurgeOwedKey) != true) return true;
      if (AppConfig.web3Enabled && !await clearCachedMnemonic()) return false;
      return await _finishOwedLocalSecurityCleanup();
    } catch (e) {
      _walletLog('failed to retry local lock cleanup (${e.runtimeType})');
      return false;
    }
  }

  Future<void> _requireLocalSecurityCleanupComplete({
    bool includePhrasePurge = false,
  }) async {
    if (!await retryOwedLocalSecurityCleanup()) {
      throw const LocalSecurityCleanupPendingException();
    }
    if (!includePhrasePurge || !AppConfig.web3Enabled) return;
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.reload();
      if (prefs.getBool(pendingMnemonicPurgeKey) == true &&
          !await clearCachedMnemonic()) {
        throw const LocalSecurityCleanupPendingException();
      }
      await prefs.reload();
      if (prefs.getBool(localSecurityPurgeOwedKey) == true ||
          prefs.getBool(pendingMnemonicPurgeKey) == true) {
        throw const LocalSecurityCleanupPendingException();
      }
    } on LocalSecurityCleanupPendingException {
      rethrow;
    } catch (_) {
      throw const LocalSecurityCleanupPendingException();
    }
  }

  Future<bool> _finishOwedLocalSecurityCleanup() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      if (prefs.getBool(localSecurityPurgeOwedKey) != true) return true;
      if (prefs.getBool(pendingMnemonicPurgeKey) == true) return false;
      final phrase = await _secureStorage
          .read(key: 'cached_mnemonic')
          .timeout(_secureStorageOpTimeout);
      if (phrase != null) return false;
      await _pinAuth.clearPinIf(
        () async => prefs.getBool(localSecurityPurgeOwedKey) == true,
        timeout: const Duration(seconds: 3),
        afterClear: () async {
          if (prefs.getBool(localSecurityPurgeOwedKey) != true) return;
          for (final key in localSecurityPreferenceKeys) {
            if (prefs.containsKey(key) && !await prefs.remove(key)) {
              await prefs.reload();
              throw StateError('Local lock preference cleanup failed');
            }
          }
          if (!await prefs.remove(localSecurityPurgeOwedKey)) {
            await prefs.reload();
            throw const LocalSecurityCleanupPendingException();
          }
        },
      );
      await prefs.reload();
      return prefs.getBool(localSecurityPurgeOwedKey) != true;
    } catch (e) {
      _walletLog('failed to finish local lock cleanup (${e.runtimeType})');
      try {
        final prefs = await SharedPreferences.getInstance();
        await prefs.reload();
      } catch (_) {}
      return false;
    }
  }

  /// Reads the cached mnemonic without performing any local authentication.
  /// Callers must enforce their own security gate before calling this.
  /// Returns null while a purge is pending. The phrase is then never revealed,
  /// and the purge is retried here without throwing.
  Future<String?> readCachedMnemonic() =>
      _withMnemonicStorageMutation(_readCachedMnemonic);

  /// The stored phrase, only when it is the phrase of [walletAddress].
  Future<String?> readCachedMnemonicForWallet(String walletAddress) async {
    final phrase = (await readCachedMnemonic() ?? '').trim();
    if (phrase.isEmpty) return null;
    final derived = await _solanaWalletService!.derivePreferredKeyPair(phrase);
    if (!WalletUtils.equals(derived.address, walletAddress)) {
      throw WalletRecoveryPhraseWalletMismatchException(derived.address);
    }
    return phrase;
  }

  /// The stored phrase and whose it is. Null when none can be read. An answer
  /// about the account that cannot be had now never hides the phrase.
  Future<StoredRecoveryPhrase?> readStoredRecoveryPhrase() async {
    final phrase = (await readCachedMnemonic() ?? '').trim();
    if (phrase.isEmpty) return null;
    final wallet = await _walletOfPhrase(phrase);
    return StoredRecoveryPhrase(
      phrase: phrase,
      walletAddress: wallet,
      ofAnotherAccount: wallet.isNotEmpty && await _isForeignWallet(wallet),
    );
  }

  Future<String> _walletOfPhrase(String phrase) async {
    try {
      return (await _solanaWalletService!.derivePreferredKeyPair(phrase))
          .address;
    } catch (_) {
      return '';
    }
  }

  /// A stored phrase never takes the place of another wallet that was in use
  /// here last: that would end the session of its account.
  Future<bool> _waitsBesideAnotherWallet(String phrase) async {
    final prefs = await SharedPreferences.getInstance();
    final inUse = (prefs.getString('wallet_address') ?? '').trim();
    // An account id may stand in place of a wallet in older preferences.
    if (inUse.isEmpty || WalletUtils.isAccountUuid(inUse)) return false;
    final wallet = await _walletOfPhrase(phrase);
    return wallet.isNotEmpty && !WalletUtils.equals(wallet, inUse);
  }

  /// Age ends only a phrase whose wallet is known to be saved.
  Future<bool> _isMnemonicExpired(String phrase, String? timestamp) async {
    final ts = int.tryParse(timestamp ?? '');
    if (ts == null) return false;
    final age =
        DateTime.now().difference(DateTime.fromMillisecondsSinceEpoch(ts));
    return age.inDays >= 7 &&
        await _isWalletKnownSaved(await _walletOfPhrase(phrase));
  }

  Future<bool> _isForeignWallet(String wallet) async {
    final account = _apiService.authAccountKey;
    if (account.isEmpty) return false;
    if (_apiService.authWalletAddress.isEmpty) {
      final madeFor = await _linkWalletMadeFor(wallet);
      if (madeFor.isNotEmpty) return madeFor != account;
    }
    final own = await readAccountWallet();
    return (own ?? '').isNotEmpty && !WalletUtils.equals(own, wallet);
  }

  /// The signed-in account's own wallet: empty when it has none, null when that
  /// cannot be known now. Asked while a person waits, so not for long.
  Future<String?> readAccountWallet() => _apiService
      .readAccountWallet()
      .timeout(const Duration(seconds: 5), onTimeout: () => null);

  /// The account the link step made [wallet] for, or empty.
  Future<String> _linkWalletMadeFor(String wallet) async {
    final prefs = await SharedPreferences.getInstance();
    final made = prefs.getString(PreferenceKeys.linkWalletMadeForV1) ?? '';
    return made.startsWith('$wallet|') ? made.substring(wallet.length + 1) : '';
  }

  Future<String?> _readCachedMnemonic() async {
    if (!AppConfig.web3Enabled) return null;
    if (_reportWalletUnavailable()) return null;
    _recoveryPhraseStorageFailed = false;
    try {
      final prefs = await SharedPreferences.getInstance();
      if (prefs.getBool(pendingMnemonicPurgeKey) == true) {
        _walletLog('cached mnemonic read refused: purge pending');
        await _reconcileCachedMnemonic();
        return null;
      }
      if (prefs.getBool(localSecurityPurgeOwedKey) == true) return null;
      await _finishOwedLocalSecurityCleanup();
      final refreshedPrefs = await SharedPreferences.getInstance();
      if (refreshedPrefs.getBool(localSecurityPurgeOwedKey) == true) {
        return null;
      }
      final phrase = await _secureStorage
          .read(key: 'cached_mnemonic')
          .timeout(_secureStorageOpTimeout);
      _desiredCachedMnemonic ??= phrase;
      if (phrase != _desiredCachedMnemonic) {
        await _reconcileCachedMnemonic();
        final reconciled = await _secureStorage
            .read(key: 'cached_mnemonic')
            .timeout(_secureStorageOpTimeout);
        final refreshedPrefs = await SharedPreferences.getInstance();
        return refreshedPrefs.getBool(pendingMnemonicPurgeKey) == true ||
                reconciled != _desiredCachedMnemonic
            ? null
            : reconciled;
      }
      return phrase;
    } catch (e) {
      _recoveryPhraseStorageFailed = true;
      _walletLog('failed to read cached mnemonic (${e.runtimeType})');
      return null;
    }
  }

  Future<_MnemonicCacheSnapshot> _snapshotMnemonicCache() =>
      _withMnemonicStorageMutation(() async {
        final prefs = await SharedPreferences.getInstance();
        if (prefs.getBool(localSecurityPurgeOwedKey) == true) {
          return const _MnemonicCacheSnapshot(phrase: null, timestamp: null);
        }
        if (prefs.getBool(pendingMnemonicPurgeKey) == true) {
          return const _MnemonicCacheSnapshot(phrase: null, timestamp: null);
        }
        final phrase = await _secureStorage
            .read(key: 'cached_mnemonic')
            .timeout(_secureStorageOpTimeout);
        final timestamp = await _secureStorage
            .read(key: 'cached_mnemonic_ts')
            .timeout(_secureStorageOpTimeout);
        return _MnemonicCacheSnapshot(
          phrase: _desiredCachedMnemonic ??= phrase,
          timestamp: timestamp,
        );
      });

  Future<void> _restoreMnemonicCache(_MnemonicCacheSnapshot snapshot) =>
      _withMnemonicStorageMutation(() async {
        // A mark left by a phrase just dropped would delete the earlier one.
        await _setPendingMnemonicPurge(snapshot.phrase == null);
        _desiredCachedMnemonic = snapshot.phrase;
        if (snapshot.phrase == null) {
          await _deleteMnemonicCacheValue('cached_mnemonic');
        } else {
          await _writeMnemonicCacheValue('cached_mnemonic', snapshot.phrase!);
        }
        if (snapshot.timestamp == null) {
          await _deleteMnemonicCacheValue('cached_mnemonic_ts');
        } else {
          await _writeMnemonicCacheValue(
            'cached_mnemonic_ts',
            snapshot.timestamp!,
          );
        }
        await _reconcileCachedMnemonic();
      });

  /// True when a cached recovery phrase may still be in secure storage. A read
  /// that fails or times out counts as "may still be present".
  Future<bool> cachedMnemonicMayRemain() async {
    if (!AppConfig.web3Enabled) return false;
    if (_reportWalletUnavailable()) return false;
    try {
      final phrase = await _secureStorage
          .read(key: 'cached_mnemonic')
          .timeout(_secureStorageOpTimeout);
      return phrase != null;
    } catch (e) {
      _walletLog('failed to check cached mnemonic presence: $e');
      return true;
    }
  }

  /// Whether a person confirmed the phrase of [wallet] as saved, or an encrypted
  /// backup of it is confirmed. Anything that cannot be read counts as not.
  Future<bool> _isWalletKnownSaved(String wallet) async {
    if (wallet.isEmpty) return false;
    try {
      final prefs = await SharedPreferences.getInstance();
      bool marked(String prefix) =>
          prefs.getBool(_walletScopedPreferenceKey(
              prefix: prefix, walletAddress: wallet)) ??
          false;
      if (marked(PreferenceKeys.walletMnemonicBackupRequiredV1Prefix)) {
        return false;
      }
      if (WalletUtils.equals(wallet, _currentWalletAddress) &&
          _mnemonicBackupRequiredForAuthority) {
        return false;
      }
      if (marked(PreferenceKeys.walletMnemonicBackedUpV1Prefix)) return true;
      return !_hasPendingBackupRefresh(wallet) &&
          _encryptedWalletBackupStatusKnown &&
          _encryptedWalletBackupError == null &&
          WalletUtils.equals(
              _encryptedWalletBackupDefinition?.walletAddress, wallet);
    } catch (e) {
      _walletLog('failed to read the backup marks (${e.runtimeType})');
      return false;
    }
  }

  Future<bool> _readMnemonicBackedUp(String targetWallet) async {
    final prefs = await SharedPreferences.getInstance();
    final backedUpKey = _walletScopedPreferenceKey(
      prefix: PreferenceKeys.walletMnemonicBackedUpV1Prefix,
      walletAddress: targetWallet,
    );
    return prefs.getBool(backedUpKey) ?? false;
  }

  /// A completed phrase row needs a readable local phrase and its explicit
  /// saved mark. A missing mark or unreadable phrase remains incomplete.
  Future<bool> isMnemonicBackupConfirmed({String? walletAddress}) async {
    if (_reportWalletUnavailable()) return false;
    final targetWallet = (walletAddress ?? _currentWalletAddress ?? '').trim();
    if (targetWallet.isEmpty) return false;
    try {
      final phrase = await readCachedMnemonicForWallet(targetWallet);
      if (phrase == null || phrase.isEmpty) return false;
      return !(await _readMnemonicBackupRequired(targetWallet)) &&
          !(WalletUtils.equals(targetWallet, _currentWalletAddress) &&
              _mnemonicBackupRequiredForAuthority) &&
          await _readMnemonicBackedUp(targetWallet);
    } catch (e) {
      _walletLog('failed to confirm local phrase backup (${e.runtimeType})');
      return false;
    }
  }

  /// Asked before a step a person chose deletes the stored phrase, or replaces
  /// it with the phrase of [replacedBy].
  Future<CachedMnemonicDeletionRisk> getCachedMnemonicDeletionRisk({
    String? replacedBy,
  }) async {
    const none = CachedMnemonicDeletionRisk(mayBeLost: false);
    if (!walletOperationsAvailable) return none;
    final phrase = (await readCachedMnemonic() ?? '').trim();
    if (phrase.isEmpty) {
      return await cachedMnemonicMayRemain() && await _mayHoldLocalWallet()
          ? const CachedMnemonicDeletionRisk(mayBeLost: true)
          : none;
    }
    final wallet = await _walletOfPhrase(phrase);
    if (wallet.isNotEmpty && WalletUtils.equals(wallet, replacedBy)) {
      return none;
    }
    return CachedMnemonicDeletionRisk(
      mayBeLost: !await _isWalletKnownSaved(wallet),
      walletAddress: wallet,
    );
  }

  /// For a store that cannot be read: a device that never held a wallet has
  /// nothing to lose.
  Future<bool> _mayHoldLocalWallet() async {
    if ((_currentWalletAddress ?? '').isNotEmpty) return true;
    try {
      final prefs = await SharedPreferences.getInstance();
      final required = prefs.getKeys().any((key) =>
          key.startsWith(PreferenceKeys.walletMnemonicBackupRequiredV1Prefix) &&
          prefs.get(key) == true);
      if (required) return true;
      if ((prefs.getString(PreferenceKeys.linkWalletMadeForV1) ?? '')
          .trim()
          .isNotEmpty) {
        return true;
      }
      for (final key in const <String>[
        'wallet_address',
        'walletAddress',
        'wallet',
        'has_wallet',
      ]) {
        final value = prefs.get(key);
        if (value is String && value.trim().isNotEmpty) return true;
        if (value == true) return true;
      }
      return false;
    } catch (_) {
      return true;
    }
  }

  // Only confirmed backups may age out.
  Future<bool> _cacheMnemonic(
    String mnemonic, {
    bool Function()? sessionStillValid,
  }) =>
      _withMnemonicStorageMutation(() async {
        if (!AppConfig.web3Enabled) return false;
        if (sessionStillValid != null && !sessionStillValid()) return false;
        _recoveryPhraseStorageFailed = false;
        // No purge mark here: an app closed during this save would erase the
        // phrase at its next start, and it may be the only copy. A deletion an
        // earlier logout still owes is therefore done first. One that cannot be
        // done keeps its mark until the new phrase is read back.
        await _finishOwedPurge();
        if (sessionStillValid != null && !sessionStillValid()) return false;
        _desiredCachedMnemonic = mnemonic;
        try {
          await _writeMnemonicCacheValue('cached_mnemonic', mnemonic);
          if (sessionStillValid != null && !sessionStillValid()) {
            await _clearStaleCachedMnemonic(mnemonic);
            return false;
          }
          final timestamp = DateTime.now().millisecondsSinceEpoch.toString();
          await _writeMnemonicCacheValue(
            'cached_mnemonic_ts',
            timestamp,
          );
          if (sessionStillValid != null && !sessionStillValid()) {
            await _clearStaleCachedMnemonic(mnemonic);
            return false;
          }
          final stored = await _secureStorage
              .read(key: 'cached_mnemonic')
              .timeout(_secureStorageOpTimeout);
          if (stored != mnemonic) {
            throw const WalletRecoveryPhraseStorageException();
          }
          if (sessionStillValid != null && !sessionStillValid()) {
            await _clearStaleCachedMnemonic(mnemonic);
            return false;
          }
          return true;
        } catch (e) {
          _recoveryPhraseStorageFailed = true;
          _walletLog('failed to cache mnemonic (${e.runtimeType})');
          if (sessionStillValid != null && !sessionStillValid()) {
            await _clearStaleCachedMnemonic(mnemonic);
          }
          return false;
        }
      });

  /// Retries saving the same newly-created phrase after secure storage failed.
  Future<bool> retryRecoveryPhraseStorage(
    String mnemonic, {
    required String walletAddress,
  }) async {
    if (_reportWalletUnavailable()) return false;
    final normalized = WalletUtils.normalizeRecoveryPhrase(mnemonic);
    final service = _solanaWalletService!;
    if (!service.validateMnemonic(normalized)) return false;
    final derived = await service.derivePreferredKeyPair(normalized);
    if (!WalletUtils.equals(derived.address, walletAddress)) {
      throw WalletRecoveryPhraseWalletMismatchException(derived.address);
    }
    if (!WalletUtils.equals(derived.address, _currentWalletAddress)) {
      return false;
    }
    final stored = await _cacheMnemonic(
      normalized,
      sessionStillValid: () =>
          WalletUtils.equals(derived.address, _currentWalletAddress),
    );
    _recoveryPhraseStorageFailed = !stored;
    notifyListeners();
    return stored;
  }

  /// Deletes what an earlier logout could not, and takes its mark away.
  Future<void> _finishOwedPurge() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      if (prefs.getBool(pendingMnemonicPurgeKey) != true) {
        await _finishOwedLocalSecurityCleanup();
        return;
      }
    } catch (e) {
      _walletLog('failed to read the pending mnemonic purge flag: $e');
      return;
    }
    _desiredCachedMnemonic = null;
    if (await _clearCachedMnemonicNow() && _pendingMnemonicMutations.isEmpty) {
      if (await _setPendingMnemonicPurge(false)) {
        await _finishOwedLocalSecurityCleanup();
      }
    }
  }

  Future<void> _writeMnemonicCacheValue(String key, String value) async {
    await _awaitMnemonicCacheMutation(
      _secureStorage.write(key: key, value: value),
    );
  }

  Future<void> _deleteMnemonicCacheValue(String key) async {
    await _awaitMnemonicCacheMutation(_secureStorage.delete(key: key));
  }

  Future<void> _awaitMnemonicCacheMutation(
    Future<void> mutation, {
    bool reconcileWhenSettled = true,
  }) async {
    try {
      await mutation.timeout(_secureStorageOpTimeout);
    } on TimeoutException {
      _trackLateMnemonicMutation(mutation);
      rethrow;
    } catch (_) {
      if (reconcileWhenSettled) await _reconcileCachedMnemonic();
      rethrow;
    }
    if (reconcileWhenSettled) await _reconcileCachedMnemonic();
  }

  void _trackLateMnemonicMutation(Future<void> mutation) {
    _pendingMnemonicMutations.add(mutation);
    unawaited(mutation.then<void>(
      (_) => _finishLateMnemonicMutation(mutation),
      onError: (Object _, StackTrace __) =>
          _finishLateMnemonicMutation(mutation),
    ));
  }

  Future<void> _finishLateMnemonicMutation(Future<void> mutation) =>
      _withMnemonicStorageMutation(() async {
        _pendingMnemonicMutations.remove(mutation);
        await _reconcileCachedMnemonic();
      });

  /// Brings secure storage to [_desiredCachedMnemonic]. The purge mark is the
  /// only licence to delete, and only a phrase meant to be gone may set it.
  Future<bool> _reconcileCachedMnemonic() async {
    if (!AppConfig.web3Enabled) return true;
    final desired = _desiredCachedMnemonic;
    try {
      if (desired == null) {
        final prefs = await SharedPreferences.getInstance();
        if (prefs.getBool(pendingMnemonicPurgeKey) != true) {
          await _finishOwedLocalSecurityCleanup();
          return true;
        }
      }
      var cached = await _secureStorage
          .read(key: 'cached_mnemonic')
          .timeout(_secureStorageOpTimeout);
      if (cached != desired) {
        if (desired == null) {
          await _awaitMnemonicCacheMutation(
            _secureStorage.delete(key: 'cached_mnemonic'),
            reconcileWhenSettled: false,
          );
        } else {
          await _awaitMnemonicCacheMutation(
            _secureStorage.write(key: 'cached_mnemonic', value: desired),
            reconcileWhenSettled: false,
          );
        }
        cached = await _secureStorage
            .read(key: 'cached_mnemonic')
            .timeout(_secureStorageOpTimeout);
      }
      var timestamp = await _secureStorage
          .read(key: 'cached_mnemonic_ts')
          .timeout(_secureStorageOpTimeout);
      if (desired == null && timestamp != null) {
        await _awaitMnemonicCacheMutation(
          _secureStorage.delete(key: 'cached_mnemonic_ts'),
          reconcileWhenSettled: false,
        );
        timestamp = await _secureStorage
            .read(key: 'cached_mnemonic_ts')
            .timeout(_secureStorageOpTimeout);
      }
      // A phrase read back is safe to keep even while an older call is still
      // open: that call is reconciled when it settles. A deletion is not done
      // until no open call can bring the phrase back.
      final confirmed = desired != null
          ? cached == desired
          : cached == null &&
              timestamp == null &&
              _pendingMnemonicMutations.isEmpty;
      if (confirmed) {
        final markerRemoved = await _setPendingMnemonicPurge(false);
        if (!markerRemoved) return false;
        if (desired == null) await _finishOwedLocalSecurityCleanup();
        return true;
      }
      return false;
    } catch (e) {
      _walletLog('failed to reconcile cached mnemonic (${e.runtimeType})');
      return false;
    }
  }

  Future<void> _clearStaleCachedMnemonic(String mnemonic) async {
    if (_desiredCachedMnemonic != mnemonic) return;
    await _setPendingMnemonicPurge(true);
    _desiredCachedMnemonic = null;
    await _reconcileCachedMnemonic();
  }

  /// Deletes the cached recovery phrase and its timestamp. Returns true only
  /// when both values are absent and no timed-out storage operation can still
  /// change the phrase.
  Future<bool> clearCachedMnemonic() => _withMnemonicStorageMutation(() async {
        await _setPendingMnemonicPurge(true);
        _desiredCachedMnemonic = null;
        final purged = await _clearCachedMnemonicNow();
        if (!purged || _pendingMnemonicMutations.isNotEmpty) return false;
        return _reconcileCachedMnemonic();
      });

  Future<bool> _clearCachedMnemonicNow() async {
    if (!AppConfig.web3Enabled) return false;
    // No phrase should be imported once it is being removed.
    _cancelImportRetry();
    try {
      await _deleteMnemonicCacheValue('cached_mnemonic');
    } catch (e) {
      _walletLog('failed to clear cached mnemonic: $e');
    }
    try {
      final phrase = await _secureStorage
          .read(key: 'cached_mnemonic')
          .timeout(_secureStorageOpTimeout);
      if (phrase != null) return false;
    } catch (e) {
      _walletLog('failed to verify cached mnemonic deletion: $e');
      await _setPendingMnemonicPurge(true);
      return false;
    }
    try {
      await _deleteMnemonicCacheValue('cached_mnemonic_ts');
    } catch (e) {
      _walletLog('failed to clear cached mnemonic timestamp: $e');
    }
    try {
      final phrase = await _secureStorage
          .read(key: 'cached_mnemonic')
          .timeout(_secureStorageOpTimeout);
      final timestamp = await _secureStorage
          .read(key: 'cached_mnemonic_ts')
          .timeout(_secureStorageOpTimeout);
      return phrase == null && timestamp == null;
    } catch (e) {
      _walletLog('failed to verify cached mnemonic purge: $e');
      await _setPendingMnemonicPurge(true);
      return false;
    }
  }

  static const String pendingMnemonicPurgeKey = 'pending_mnemonic_purge';

  /// Persists or clears the "purge the cached phrase at next startup" flag.
  Future<bool> _setPendingMnemonicPurge(bool pending) async {
    if (!AppConfig.web3Enabled) return true;
    try {
      final prefs = await SharedPreferences.getInstance();
      if (pending) {
        await prefs.setBool(pendingMnemonicPurgeKey, true);
        return prefs.getBool(pendingMnemonicPurgeKey) == true;
      }
      if (prefs.getBool(pendingMnemonicPurgeKey) != true) return true;
      if (await prefs.remove(pendingMnemonicPurgeKey)) return true;
      await prefs.reload();
      _walletLog('cached mnemonic purge remains pending');
      return false;
    } catch (e) {
      _walletLog(
        'failed to confirm cached mnemonic purge marker (${e.runtimeType})',
      );
      if (!pending) {
        try {
          final prefs = await SharedPreferences.getInstance();
          await prefs.reload();
        } catch (_) {}
      }
      return false;
    }
  }

  /// Test seam for the startup cached-wallet path.
  @visibleForTesting
  Future<void> loadCachedWalletForTesting() => _loadCachedWallet();

  @visibleForTesting
  Future<void> cacheMnemonicForTesting(String mnemonic) async {
    await _cacheMnemonic(mnemonic);
  }

  @visibleForTesting
  Future<void> cancelMnemonicImportForTesting() async {
    final snapshot = await _snapshotMnemonicCache();
    await _restoreMnemonicCache(snapshot);
  }

  @visibleForTesting
  Future<void> restoreCachedMnemonicForTesting(
    String? phrase,
    String? timestamp,
  ) =>
      _restoreMnemonicCache(
        _MnemonicCacheSnapshot(phrase: phrase, timestamp: timestamp),
      );

  @visibleForTesting
  void setWalletForTesting(Wallet? wallet) {
    _wallet = wallet;
    _tokens = List<Token>.of(wallet?.tokens ?? const <Token>[]);
    _transactions =
        List<WalletTransaction>.of(wallet?.transactions ?? const []);
  }

  Future<void> _loadCachedWallet() async {
    if (!walletOperationsAvailable) return;
    try {
      _walletLog('_loadCachedWallet: starting cached wallet check');
      final prefs = await SharedPreferences.getInstance();
      if (prefs.getBool(pendingMnemonicPurgeKey) == true) {
        // A logout could not delete the phrase. Purge it now and never import it.
        if (_desiredCachedMnemonic == null) {
          final purged = await clearCachedMnemonic();
          _walletLog(purged
              ? 'pending mnemonic purge completed; not importing'
              : 'pending mnemonic purge still failing; not importing');
        } else {
          await _withMnemonicStorageMutation(_reconcileCachedMnemonic);
        }
        return;
      }
      if (prefs.getBool(localSecurityPurgeOwedKey) == true) return;
      final cached = await _withMnemonicStorageMutation(() async {
        final currentPrefs = await SharedPreferences.getInstance();
        if (currentPrefs.getBool(localSecurityPurgeOwedKey) == true) {
          return (phrase: null, timestamp: null);
        }
        var phrase = await _secureStorage
            .read(key: 'cached_mnemonic')
            .timeout(_secureStorageOpTimeout);
        final timestamp = await _secureStorage
            .read(key: 'cached_mnemonic_ts')
            .timeout(_secureStorageOpTimeout);
        final afterReadPrefs = await SharedPreferences.getInstance();
        if (afterReadPrefs.getBool(pendingMnemonicPurgeKey) == true ||
            afterReadPrefs.getBool(localSecurityPurgeOwedKey) == true) {
          return (phrase: null, timestamp: timestamp);
        }
        _desiredCachedMnemonic ??= phrase;
        if (phrase != _desiredCachedMnemonic) {
          await _reconcileCachedMnemonic();
          phrase = await _secureStorage
              .read(key: 'cached_mnemonic')
              .timeout(_secureStorageOpTimeout);
          final refreshedPrefs = await SharedPreferences.getInstance();
          if (refreshedPrefs.getBool(pendingMnemonicPurgeKey) == true ||
              refreshedPrefs.getBool(localSecurityPurgeOwedKey) == true ||
              phrase != _desiredCachedMnemonic) {
            return (phrase: null, timestamp: timestamp);
          }
        }
        return (phrase: phrase, timestamp: timestamp);
      });
      final mnemonic = cached.phrase;
      final tsStr = cached.timestamp;

      if (mnemonic != null && _desiredCachedMnemonic != mnemonic) return;
      if (mnemonic != null && await _waitsBesideAnotherWallet(mnemonic)) {
        _walletLog('cached mnemonic not imported; another wallet is in use');
        if (await _isMnemonicExpired(mnemonic, tsStr)) {
          await clearCachedMnemonic();
        }
      } else if (mnemonic != null) {
        if (tsStr != null) {
          final ts = int.tryParse(tsStr);
          if (ts != null) {
            if (!await _isMnemonicExpired(mnemonic, tsStr)) {
              _walletLog('cached mnemonic kept; validating before import');
              // Validate mnemonic format first. If invalid, clear it immediately.
              try {
                final isValid =
                    _solanaWalletService!.validateMnemonic(mnemonic);
                if (!isValid) {
                  _walletLog('cached mnemonic invalid format; clearing');
                  await clearCachedMnemonic();
                  return;
                }
              } catch (e) {
                _walletLog('cached mnemonic validation failed: $e');
                // don't clear yet — may be transient
              }

              // Immediately derive the public address locally so the app appears connected,
              // then attempt to import balances/data in background. This avoids forcing the
              // user through onboarding when network/import fails temporarily.
              DerivedKeyPairResult? derived;
              try {
                derived = await _solanaWalletService!.derivePreferredKeyPair(
                  mnemonic,
                );
                if (_desiredCachedMnemonic != mnemonic) return;
                _cachedDerivedCandidate = derived;
                try {
                  _solanaWalletService.setActiveKeyPair(derived.hdKeyPair);
                } catch (e) {
                  _walletLog(
                      'failed to set active keypair from cached mnemonic: $e');
                }
                _currentWalletAddress = derived.address;
                SolanaWalletConnectService.instance
                    .updateActiveWalletAddress(_currentWalletAddress);

                // Save to SharedPreferences for profile provider
                await _persistWalletIdentity(
                  _currentWalletAddress!,
                  sessionStillValid: () => _desiredCachedMnemonic == mnemonic,
                );
                if (_desiredCachedMnemonic != mnemonic) return;
                _apiService.setPreferredWalletAddress(_currentWalletAddress);

                notifyListeners();
                // Attempt to load data in background (don't block startup)
                _loadData().then((_) {
                  notifyListeners();
                });
              } catch (e) {
                _walletLog('failed to derive keypair from cached mnemonic: $e');
              }

              // Attempt import of full wallet state; if it fails, schedule retries.
              if (_desiredCachedMnemonic != mnemonic) return;
              final success =
                  await _attemptImportFromCache(mnemonic, derived: derived);
              if (_desiredCachedMnemonic != mnemonic) return;
              if (success) return;
              if (_desiredCachedMnemonic != mnemonic) return;
              _scheduleImportRetry(mnemonic);
            } else {
              // expired
              await clearCachedMnemonic();
            }
          }
        } else {
          // No timestamp present but mnemonic exists — try to import and set timestamp on success.
          _walletLog(
              'cached mnemonic present without timestamp; attempting import');
          try {
            final isValid = _solanaWalletService!.validateMnemonic(mnemonic);
            if (!isValid) {
              _walletLog('cached mnemonic invalid format; clearing');
              await clearCachedMnemonic();
              return;
            }
          } catch (e) {
            _walletLog('cached mnemonic validation failed (no timestamp): $e');
          }

          DerivedKeyPairResult? derived;
          try {
            derived = await _solanaWalletService!.derivePreferredKeyPair(
              mnemonic,
            );
            if (_desiredCachedMnemonic != mnemonic) return;
            _cachedDerivedCandidate = derived;
            try {
              _solanaWalletService.setActiveKeyPair(derived.hdKeyPair);
            } catch (e) {
              _walletLog(
                  'failed to set active keypair from cached mnemonic (no timestamp): $e');
            }
            _currentWalletAddress = derived.address;
            SolanaWalletConnectService.instance
                .updateActiveWalletAddress(_currentWalletAddress);
            await _persistWalletIdentity(
              _currentWalletAddress!,
              sessionStillValid: () => _desiredCachedMnemonic == mnemonic,
            );
            if (_desiredCachedMnemonic != mnemonic) return;
            _apiService.setPreferredWalletAddress(_currentWalletAddress);
            notifyListeners();
            _loadData();
          } catch (e) {
            _walletLog(
                'failed to derive keypair from cached mnemonic (no timestamp): $e');
          }

          if (_desiredCachedMnemonic != mnemonic) return;
          final success =
              await _attemptImportFromCache(mnemonic, derived: derived);
          if (_desiredCachedMnemonic != mnemonic) return;
          if (success) {
            // Set a fresh timestamp so subsequent runs treat it as recent
            try {
              if (_desiredCachedMnemonic != mnemonic) return;
              await _withMnemonicStorageMutation(
                () => _writeMnemonicCacheValue(
                  'cached_mnemonic_ts',
                  DateTime.now().millisecondsSinceEpoch.toString(),
                ),
              );
              if (_desiredCachedMnemonic != mnemonic) return;
            } catch (e) {
              _walletLog('failed to write cached_mnemonic_ts after import: $e');
            }
            return;
          }
          if (_desiredCachedMnemonic != mnemonic) return;
          _scheduleImportRetry(mnemonic);
        }
      } else {
        // No cached mnemonic found.
      }
    } catch (e) {
      _walletLog('error loading cached wallet: $e');
    }

    // Fallback: if no cached mnemonic restored a wallet, try SharedPreferences so web
    // refreshes keep a read-only connection at minimum.
    if (_currentWalletAddress == null || _currentWalletAddress!.isEmpty) {
      try {
        final prefs = await SharedPreferences.getInstance();
        final storedAddress = (prefs.getString('wallet_address') ??
                prefs.getString('walletAddress') ??
                prefs.getString('wallet'))
            ?.trim();
        if (storedAddress != null && storedAddress.isNotEmpty) {
          // Restore the remembered address only. Balances, tokens and history
          // load when a wallet screen asks (ensureWalletData), so startup no
          // longer waits on four Solana RPCs and a profile sync for an
          // identity that cannot sign anything.
          _currentWalletAddress = storedAddress;
          _apiService.setPreferredWalletAddress(storedAddress);
        }
      } catch (e) {
        _walletLog('fallback restore failed: $e');
      }
    }
  }

  // Attempt import immediately (returns true on success)
  Future<bool> _attemptImportFromCache(String mnemonic,
      {DerivedKeyPairResult? derived}) async {
    if (_desiredCachedMnemonic != mnemonic) return false;
    try {
      final candidate = derived ?? _cachedDerivedCandidate;
      await importWalletFromMnemonic(
        mnemonic,
        preDerived: candidate,
        markBackedUp: false,
        // Restoring a signer (including retries) cannot confirm creation.
        syncBackend: false,
        sessionStillValid: () => _desiredCachedMnemonic == mnemonic,
      );
      if (_desiredCachedMnemonic != mnemonic) return false;
      _cachedDerivedCandidate = null;
      // reset retry state
      _importRetryAttempts = 0;
      _invalidateImportRetry();
      return true;
    } catch (e, stackTrace) {
      if (_desiredCachedMnemonic != mnemonic) return false;
      _walletLog('import attempt failed: $e\n$stackTrace');
      _importRetryAttempts += 1;
      return false;
    }
  }

  void _cancelImportRetry() => _invalidateImportRetry();

  void _invalidateImportRetry() {
    _importRetryGeneration++;
    _importRetryTimer?.cancel();
    _importRetryTimer = null;
  }

  void _scheduleImportRetry(String mnemonic) {
    try {
      if (_importRetryAttempts >= _maxImportRetryAttempts) {
        _walletLog('max import retry attempts reached; giving up');
        return;
      }

      _invalidateImportRetry();
      final generation = _importRetryGeneration;
      final multiplier = _importRetryAttempts + 1;
      final delay =
          Duration(seconds: _baseImportRetryDelay.inSeconds * multiplier);
      _walletLog('scheduling mnemonic import retry in ${delay.inSeconds}s');
      _importRetryTimer = Timer(delay, () async {
        // Only retry if still have cached mnemonic and not imported yet
        // Same gate as readCachedMnemonic: a pending purge yields null here too.
        final cached = await readCachedMnemonic();
        // The read is awaited, so a purge or a newer schedule may have started
        // meanwhile. Drop the phrase unless this retry is still current and no
        // purge is pending.
        if (generation != _importRetryGeneration ||
            cached == null ||
            cached != mnemonic ||
            cached != _desiredCachedMnemonic) {
          return;
        }
        final prefs = await SharedPreferences.getInstance();
        if (generation != _importRetryGeneration ||
            prefs.getBool(pendingMnemonicPurgeKey) == true ||
            prefs.getBool(localSecurityPurgeOwedKey) == true ||
            cached != _desiredCachedMnemonic) {
          return;
        }
        final ok = await _attemptImportFromCache(cached,
            derived: _cachedDerivedCandidate);
        if (generation != _importRetryGeneration ||
            cached != _desiredCachedMnemonic) {
          return;
        }
        if (!ok) {
          // If still failing and attempts not exhausted, schedule another
          if (_importRetryAttempts < _maxImportRetryAttempts) {
            _scheduleImportRetry(cached);
          } else {
            _walletLog('import retries exhausted');
          }
        }
      });
    } catch (e) {
      _walletLog('failed to schedule import retry: $e');
    }
  }

  // Getters
  Wallet? get wallet => _wallet;
  bool get holdingsAreCurrent =>
      wallet == null || wallet!.address.trim() == currentWalletAddress?.trim();

  /// The latest read of this wallet failed, in whole or for its history.
  /// Unlike [lastError] it is not cleared by other steps (import, sign-in).
  bool get holdingsReadFailed =>
      _walletDataUnreadKey != null && _walletDataUnreadKey == _walletDataKey;

  bool get balanceReadFailed => holdingsReadFailed && _walletBalanceReadFailed;

  bool get tokenListReadFailed =>
      holdingsReadFailed && _walletTokenListReadFailed;

  bool get transactionHistoryReadFailed =>
      holdingsReadFailed &&
      (_walletTransactionHistoryReadFailed ||
          _walletDataLoadedKey != _walletDataKey);

  bool get transactionHistoryWasRead {
    final key = _walletDataKey;
    return key != null &&
        key.isNotEmpty &&
        _walletDataLoadedKey == key &&
        !transactionHistoryReadFailed;
  }

  /// This wallet's balances are on their way, or about to be asked for.
  bool get holdingsArePending =>
      isLoading ||
      (wallet == null &&
          !holdingsReadFailed &&
          (currentWalletAddress ?? '').trim().isNotEmpty);

  /// The balances of this wallet could not be read, and none read earlier
  /// stand in for them.
  bool get holdingsDidNotLoad =>
      holdingsReadFailed && wallet == null && tokens.isEmpty && !isLoading;

  List<Token> get transferTokens => holdingsAreCurrent
      ? tokens
          .where((t) =>
              t.type != TokenType.nft &&
              t.contractAddress.isNotEmpty &&
              (t.contractAddress != 'native' || t.isSol))
          .toList()
      : <Token>[];

  Token? transactionToken(String? mint) {
    for (final token in transferTokens) {
      if (token.contractAddress == mint) return token;
    }
    return null;
  }

  List<Token> get tokens => List.unmodifiable(_tokens);
  List<WalletTransaction> get transactions =>
      List.unmodifiable(_visibleTransactions(_transactions));
  List<WalletTransaction> get rawTransactions =>
      List.unmodifiable(_transactions);
  bool get isLoading => _isLoading;
  bool get isBalanceVisible => _isBalanceVisible;
  double get totalBalance => _wallet?.totalValue ?? 0.0;

  /// Whether a trustworthy price source backs [totalBalance].
  ///
  /// No price feed is integrated, so token balances are reported but no fiat valuation is.
  /// Surfaces must hide monetary totals rather than present an invented number as real value.
  bool get hasFiatValuation => false;
  String? get currentWalletAddress => _currentWalletAddress;
  bool get hasWalletIdentity =>
      _currentWalletAddress != null && _currentWalletAddress!.isNotEmpty;
  bool get hasLocalSigner => _localSignerMatchesCurrentWallet;
  bool get hasExternalSigner => _externalSignerMatchesCurrentWallet;
  bool get hasSigner => hasLocalSigner || hasExternalSigner;
  bool get isReadOnlySession => authority.isReadOnlyWallet;
  bool get canTransact => authority.canTransact;
  bool get isConnected => canTransact;
  bool get hasActiveKeyPair => hasLocalSigner;
  String? get externalSignerAddress => _externalSignerAddress;
  String? get externalSignerName => _externalSignerName;
  bool get externalWalletConnected => hasExternalSigner;
  SolanaWalletService? get solanaWalletService => _solanaWalletService;
  EncryptedWalletBackupDefinition? get encryptedWalletBackupDefinition =>
      _encryptedWalletBackupDefinition;
  bool get isEncryptedWalletBackupLoading => _encryptedWalletBackupLoading;
  bool get isWalletBackupRecoveryInProgress => _walletBackupRecoveryInProgress;
  String? get encryptedWalletBackupError => _encryptedWalletBackupError;
  bool get hasEncryptedWalletBackup {
    final backup = _encryptedWalletBackupDefinition;
    if (backup == null) return false;
    final targetWallet = (backup.walletAddress).trim();
    if (targetWallet.isEmpty) return false;
    final currentWallet = (_currentWalletAddress ?? '').trim();
    if (currentWallet.isEmpty) return false;
    return WalletUtils.equals(currentWallet, targetWallet);
  }

  DateTime? get encryptedWalletBackupLastVerifiedAt =>
      _encryptedWalletBackupDefinition?.lastVerifiedAt;
  List<WalletBackupPasskeyDefinition> get encryptedWalletBackupPasskeys =>
      _encryptedWalletBackupDefinition?.passkeys ??
      const <WalletBackupPasskeyDefinition>[];
  List<WalletBackupPasskeyDefinition> get walletRecoveryPasskeys {
    final currentWallet = (_currentWalletAddress ?? '').trim();
    if (currentWallet.isEmpty ||
        !WalletUtils.equals(_walletRecoveryPasskeyWallet, currentWallet)) {
      return const <WalletBackupPasskeyDefinition>[];
    }
    return _walletRecoveryPasskeys;
  }

  bool get hasWalletRecoveryPasskeyLoadError =>
      _walletRecoveryPasskeyError != null &&
      (_currentWalletAddress ?? '').trim().isNotEmpty &&
      WalletUtils.equals(_walletRecoveryPasskeyWallet, _currentWalletAddress);

  bool get isWalletRecoveryPasskeyListLoading => _walletRecoveryPasskeyLoading;
  bool get hasEncryptedWalletBackupPasskey =>
      encryptedWalletBackupPasskeys.isNotEmpty;

  bool get _localSignerMatchesCurrentWallet {
    final signer = (_solanaWalletService?.activePublicKey ?? '').trim();
    final wallet = (_currentWalletAddress ?? '').trim();
    if (signer.isEmpty || wallet.isEmpty) return false;
    return WalletUtils.equals(signer, wallet);
  }

  bool get _externalSignerMatchesCurrentWallet {
    final signer = (_externalSignerAddress ?? '').trim();
    final wallet = (_currentWalletAddress ?? '').trim();
    if (signer.isEmpty || wallet.isEmpty) return false;
    return WalletUtils.equals(signer, wallet);
  }

  WalletAuthoritySnapshot get authority {
    final hasWallet = hasWalletIdentity;
    final localReady =
        !_sessionWalletAuthorityBlocked && _localSignerMatchesCurrentWallet;
    final externalReady =
        !_sessionWalletAuthorityBlocked && _externalSignerMatchesCurrentWallet;
    final canSign = hasWallet && (localReady || externalReady);
    final hasBackup = hasEncryptedWalletBackup;
    final hasPasskey = hasEncryptedWalletBackupPasskey;
    final recoveryNeeded = hasWallet &&
        !canSign &&
        _encryptedWalletBackupStatusKnown &&
        !hasBackup;
    final accountRole =
        (_apiService.getCurrentAuthTokenClaims()?['role'] ?? 'user')
            .toString()
            .trim()
            .toLowerCase();

    final WalletAuthorityState state;
    if (canSign && localReady) {
      state = WalletAuthorityState.localSignerReady;
    } else if (canSign && externalReady) {
      state = WalletAuthorityState.externalWalletReady;
    } else if (hasWallet && hasBackup) {
      state = WalletAuthorityState.encryptedBackupAvailableSignerMissing;
    } else if (recoveryNeeded) {
      state = WalletAuthorityState.recoveryNeeded;
    } else if (hasWallet) {
      state = WalletAuthorityState.walletReadOnly;
    } else {
      state = WalletAuthorityState.noWallet;
    }

    return WalletAuthoritySnapshot(
      state: state,
      signerSource: localReady
          ? WalletSignerSource.local
          : externalReady
              ? WalletSignerSource.external
              : WalletSignerSource.none,
      accountRole: accountRole.isEmpty ? 'user' : accountRole,
      walletAddress: _currentWalletAddress,
      hasLocalSigner: localReady,
      hasExternalSigner: externalReady,
      externalWalletConnected: externalReady,
      externalWalletName: _externalSignerName,
      hasEncryptedBackup: hasBackup,
      encryptedBackupStatusKnown: _encryptedWalletBackupStatusKnown,
      hasPasskeyProtection: hasPasskey,
      mnemonicBackupRequired: _mnemonicBackupRequiredForAuthority,
      recoveryNeeded: recoveryNeeded,
    );
  }

  void _setLastError(Object error) {
    _lastError = error.toString();
    _sessionPhase = WalletSessionPhase.error;
  }

  void _clearLastError() {
    _lastError = null;
    if (_sessionPhase != WalletSessionPhase.restoring) {
      _sessionPhase = WalletSessionPhase.ready;
    }
  }

  void _setEncryptedWalletBackupDefinition(
    EncryptedWalletBackupDefinition? definition,
  ) {
    _encryptedWalletBackupDefinition = definition;
    _encryptedWalletBackupStatusKnown = true;
    _encryptedWalletBackupError = null;
  }

  String _backupWalletKey(String wallet) => wallet.trim().toLowerCase();

  bool _hasPendingBackupRefresh(String wallet) =>
      _encryptedBackupRefreshesByWallet[_backupWalletKey(wallet)]?.isNotEmpty ??
      false;

  void _finishBackupRefresh(String wallet, int request) {
    final key = _backupWalletKey(wallet);
    final requests = _encryptedBackupRefreshesByWallet[key];
    requests?.remove(request);
    if (requests != null && requests.isEmpty) {
      _encryptedBackupRefreshesByWallet.remove(key);
    }
  }

  /// Whether an answer about [target] belongs on the screen: it is about the
  /// wallet shown now. Without one, only what was also asked without one does.
  bool _backupAnswerStands(String target, String? atStart) {
    final now = (_currentWalletAddress ?? '').trim();
    if (now.isEmpty) return (atStart ?? '').trim().isEmpty;
    return WalletUtils.equals(now, target);
  }

  /// Marks work on the backup of [target] as begun. Work for another wallet
  /// than the one shown neither loads nor outdates anything on the screen.
  int _beginBackupWork(String target, String? atStart, {bool notify = true}) {
    if (!_backupAnswerStands(target, atStart)) return -1;
    if (notify) {
      _encryptedWalletBackupLoading = true;
      notifyListeners();
    }
    return ++_encryptedWalletBackupRequest;
  }

  void _clearEncryptedWalletBackupState() {
    // An answer still on its way belongs to the wallet that left.
    _encryptedWalletBackupSettled = ++_encryptedWalletBackupRequest;
    _encryptedBackupRefreshesByWallet.clear();
    _encryptedWalletBackupDefinition = null;
    _encryptedWalletBackupLoading = false;
    _walletBackupRecoveryInProgress = false;
    _encryptedWalletBackupError = null;
    _encryptedWalletBackupStatusKnown = false;
    _clearWalletRecoveryPasskeyState();
  }

  void _clearWalletRecoveryPasskeyState() {
    _walletRecoveryPasskeyRequestEpoch += 1;
    _walletRecoveryPasskeys = const <WalletBackupPasskeyDefinition>[];
    _walletRecoveryPasskeyWallet = null;
    _walletRecoveryPasskeyError = null;
    _walletRecoveryPasskeyLoading = false;
  }

  Future<_WalletImportRollbackSnapshot> _captureWalletImportSnapshot(
    SolanaWalletService solanaWalletService, {
    bool withPhrase = true,
  }) async {
    final prefs = await SharedPreferences.getInstance();
    const identityKeys = <String>[
      'wallet_address',
      'walletAddress',
      'wallet',
      'has_wallet',
    ];
    return _WalletImportRollbackSnapshot(
      address: _currentWalletAddress,
      signer: solanaWalletService.captureActiveSigner(),
      cachedDerivedCandidate: _cachedDerivedCandidate,
      wallet: _wallet,
      tokens: List<Token>.of(_tokens),
      transactions: List<WalletTransaction>.of(_transactions),
      isLoading: _isLoading,
      sessionPhase: _sessionPhase,
      lastError: _lastError,
      loadedKey: _walletDataLoadedKey,
      loadedAt: _walletDataLoadedAt,
      unreadKey: _walletDataUnreadKey,
      externalSignerAddress: _externalSignerAddress,
      externalSignerName: _externalSignerName,
      backupDefinition: _encryptedWalletBackupDefinition,
      backupRecoveryInProgress: _walletBackupRecoveryInProgress,
      backupError: _encryptedWalletBackupError,
      backupStatusKnown: _encryptedWalletBackupStatusKnown,
      mnemonicBackupRequired: _mnemonicBackupRequiredForAuthority,
      mnemonicCache: withPhrase ? await _snapshotMnemonicCache() : null,
      identityPreferences: <String, Object>{
        for (final key in identityKeys)
          if (prefs.containsKey(key)) key: prefs.get(key) as Object,
      },
      preferredWalletAddress: _apiService.preferredWalletAddress,
    );
  }

  Future<void> _rollbackWalletImportIfCurrent(
    _WalletImportRollbackSnapshot snapshot,
    SolanaWalletService solanaWalletService,
    String importedAddress,
  ) async {
    if (!WalletUtils.equals(_currentWalletAddress, importedAddress) &&
        !WalletUtils.equals(_currentWalletAddress, snapshot.address)) {
      return;
    }

    solanaWalletService.restoreActiveSigner(snapshot.signer);
    _currentWalletAddress = snapshot.address;
    _cachedDerivedCandidate = snapshot.cachedDerivedCandidate;
    _wallet = snapshot.wallet;
    _tokens = List<Token>.of(snapshot.tokens);
    _transactions = List<WalletTransaction>.of(snapshot.transactions);
    _isLoading = snapshot.isLoading;
    _sessionPhase = snapshot.sessionPhase;
    _lastError = snapshot.lastError;
    // The figures and what they belong to come back together.
    _walletDataLoadedKey = snapshot.loadedKey;
    _walletDataLoadedAt = snapshot.loadedAt;
    _walletDataUnreadKey = snapshot.unreadKey;
    _encryptedWalletBackupDefinition = snapshot.backupDefinition;
    // The work that was loading then ends by itself, or was outdated since.
    _encryptedWalletBackupLoading = false;
    _walletBackupRecoveryInProgress = snapshot.backupRecoveryInProgress;
    _encryptedWalletBackupError = snapshot.backupError;
    _encryptedWalletBackupStatusKnown = snapshot.backupStatusKnown;
    _mnemonicBackupRequiredForAuthority = snapshot.mnemonicBackupRequired;

    final external = ExternalWalletSignerService.instance;
    if (snapshot.externalSignerAddress != null &&
        external.isConnected &&
        WalletUtils.equals(
          external.connectedAddress,
          snapshot.externalSignerAddress,
        )) {
      _storeExternalSignerBinding(
        signer: external,
        address: snapshot.externalSignerAddress!,
        walletName: snapshot.externalSignerName,
      );
    } else {
      _externalSignerAddress = null;
      _externalSignerName = null;
      _stopListeningForExternalSignerInvalidation();
    }
    SolanaWalletConnectService.instance
        .updateActiveWalletAddress(_currentWalletAddress);
    // Only what the import itself wrote is undone. An account that signed in
    // meanwhile, or a logout, already set or cleared these for itself.
    if (WalletUtils.equals(
      _apiService.preferredWalletAddress,
      importedAddress,
    )) {
      _apiService.setPreferredWalletAddress(
        snapshot.preferredWalletAddress,
        persist: false,
      );
    }

    try {
      final prefs = await SharedPreferences.getInstance();
      const addressKeys = <String>['wallet_address', 'walletAddress', 'wallet'];
      bool stillNamesImport(String key) {
        final value = prefs.get(key);
        return value is String && WalletUtils.equals(value, importedAddress);
      }

      bool isUnchanged(String key) {
        final isPresent = prefs.containsKey(key);
        final wasPresent = snapshot.identityPreferences.containsKey(key);
        return isPresent == wasPresent &&
            (!isPresent || prefs.get(key) == snapshot.identityPreferences[key]);
      }

      Future<void> restorePreference(String key) async {
        final value = snapshot.identityPreferences[key];
        if (value is String) {
          await prefs.setString(key, value);
        } else if (value is bool) {
          await prefs.setBool(key, value);
        } else {
          await prefs.remove(key);
        }
      }

      // Preserve address keys changed by the account switch.
      for (final key in addressKeys) {
        if (stillNamesImport(key)) {
          await restorePreference(key);
        }
      }
      if (addressKeys.every(
        (key) => stillNamesImport(key) || isUnchanged(key),
      )) {
        await restorePreference('has_wallet');
      }
    } catch (_) {
      _walletLog('failed to restore wallet identity after cancelled import');
    }

    final mnemonicCache = snapshot.mnemonicCache;
    try {
      if (mnemonicCache != null) await _restoreMnemonicCache(mnemonicCache);
    } catch (_) {
      // The restore marked a phrase meant to be gone before it deleted
      // anything; an earlier phrase must not be marked for deletion here.
      _walletLog('failed to restore wallet cache after cancelled import');
    }
    notifyListeners();
  }

  /// While true, wallet create/import/connect keeps the wallet purely local:
  /// no wallet identity prefs are written and the API layer's preferred
  /// wallet is left untouched, so auth request routing still belongs to the
  /// signed-in account until the strict bind-wallet verification commits.
  bool _suppressAccountLinkIdentityPersistence = false;

  /// Persists the wallet identity keys. With [expectedAuthEpoch], each key is
  /// written only while the session the operation started under stands: the
  /// check precedes every write, so a session that ended during the storage
  /// await receives none of A's wallet.
  Future<void> _persistWalletIdentity(
    String address, {
    int? expectedAuthEpoch,
    bool Function()? sessionStillValid,
    String? expectedAccountKey,
  }) async {
    if (!AppConfig.web3Enabled) return;
    if (_suppressAccountLinkIdentityPersistence) return;
    final prefs = await SharedPreferences.getInstance();
    bool ended() => sessionStillValid != null
        ? !sessionStillValid()
        : _isStaleAuthEpoch(
            expectedAuthEpoch,
            forWallet: address,
            expectedAccountKey: expectedAccountKey,
          );
    if (ended()) return;
    await prefs.setString('wallet_address', address);
    if (ended()) return;
    await prefs.setString('walletAddress', address);
    if (ended()) return;
    await prefs.setString('wallet', address);
    if (ended()) return;
    await prefs.setBool('has_wallet', true);
  }

  /// Sets the API layer's preferred wallet (memory and persisted
  /// PreferenceKeys.walletAddress). With [expectedAuthEpoch] it is skipped for
  /// a session that ended, and the API's own epoch gate also covers the
  /// asynchronous persistence that follows.
  void _setPreferredWalletForIdentity(
    String address, {
    int? expectedAuthEpoch,
    bool Function()? sessionStillValid,
    String? expectedAccountKey,
  }) {
    if (_suppressAccountLinkIdentityPersistence) return;
    if (sessionStillValid != null) {
      if (!sessionStillValid()) return;
    } else if (_isStaleAuthEpoch(
      expectedAuthEpoch,
      forWallet: address,
      expectedAccountKey: expectedAccountKey,
    )) {
      return;
    }
    _apiService.setPreferredWalletAddress(
      address,
      expectedAccountKey: expectedAccountKey,
      expectedAuthSessionEpoch:
          sessionStillValid != null || expectedAuthEpoch != null
              ? _apiService.authSessionEpoch
              : null,
    );
  }

  String _walletScopedPreferenceKey({
    required String prefix,
    required String walletAddress,
  }) {
    final canonical = WalletUtils.canonical(walletAddress);
    return '$prefix:$canonical';
  }

  Future<String?> _resolveWalletAddressFromPrefs() async {
    if (!AppConfig.web3Enabled) return null;
    try {
      final prefs = await SharedPreferences.getInstance();
      final fromPrefs = (prefs.getString(PreferenceKeys.walletAddress) ??
              prefs.getString('wallet_address') ??
              prefs.getString('walletAddress') ??
              prefs.getString('wallet'))
          ?.trim();
      if (fromPrefs != null && fromPrefs.isNotEmpty) return fromPrefs;
    } catch (e) {
      _walletLog('failed to resolve wallet from prefs: $e');
    }
    return null;
  }

  Future<String?> _resolveWalletForRecovery({String? preferredWallet}) async {
    final preferred = (preferredWallet ?? '').trim();
    if (preferred.isNotEmpty) return preferred;

    final current = (_currentWalletAddress ?? '').trim();
    if (current.isNotEmpty) return current;

    final authWallet = (_apiService.getCurrentAuthWalletAddress() ?? '').trim();
    if (authWallet.isNotEmpty) return authWallet;

    return _resolveWalletAddressFromPrefs();
  }

  Future<bool> isManagedReconnectEligible() async {
    if (_reportWalletUnavailable()) return false;
    final method = await _apiService.resolveLastSignInMethod();
    return method == AuthSignInMethod.email ||
        method == AuthSignInMethod.google;
  }

  Future<ManagedWalletReconnectOutcome> recoverManagedWalletSession({
    String? walletAddress,
    bool refreshBackendSession = true,
    int? expectedAuthEpoch,
    AccountCacheScope? accountScope,
    bool Function()? sessionStillValid,
  }) async {
    if (_reportWalletUnavailable()) {
      return ManagedWalletReconnectOutcome.manualConnectRequired;
    }
    final inFlight = _managedReconnectInFlight;
    if (inFlight != null) {
      return inFlight;
    }
    // A caller that did not start from a known session is bound to the one
    // current now: the reconnect's network awaits must not outlive it.
    final reconnectFuture = _recoverManagedWalletSessionInternal(
      walletAddress: walletAddress,
      refreshBackendSession: refreshBackendSession,
      expectedAuthEpoch: expectedAuthEpoch ?? _apiService.authSessionEpoch,
      accountScope: accountScope,
      sessionStillValid: sessionStillValid,
    );
    _managedReconnectInFlight = reconnectFuture;
    try {
      return await reconnectFuture;
    } finally {
      if (identical(_managedReconnectInFlight, reconnectFuture)) {
        _managedReconnectInFlight = null;
      }
    }
  }

  /// Whether the auth session a managed reconnect started under has ended.
  ///
  /// Every committed login advances the epoch, this provider's own wallet-signed
  /// one included. With [forWallet], a wallet-signed session for that same
  /// wallet is therefore the session the operation wanted, not another
  /// account's, and the advanced epoch does not end it.
  bool _isStaleAuthEpoch(
    int? expectedAuthEpoch, {
    String? forWallet,
    String? expectedAccountKey,
  }) {
    final accountKey = (expectedAccountKey ?? '').trim();
    if (accountKey.isNotEmpty && !_apiService.isSessionOfAccount(accountKey)) {
      return true;
    }
    if (expectedAuthEpoch == null ||
        expectedAuthEpoch == _apiService.authSessionEpoch) {
      return false;
    }
    final wallet = (forWallet ?? '').trim();
    if (wallet.isEmpty) return true;
    final authWallet = (_apiService.getCurrentAuthWalletAddress() ?? '').trim();
    final sameWalletSession =
        (_apiService.getAuthToken() ?? '').trim().isNotEmpty &&
            !_apiService.hasPendingAccountSwitch &&
            WalletUtils.equals(authWallet, wallet) &&
            _apiService.getCurrentAuthLevel() == BackendAuthLevel.walletSigned;
    return !sameWalletSession;
  }

  Future<ManagedWalletReconnectOutcome> _recoverManagedWalletSessionInternal({
    String? walletAddress,
    bool refreshBackendSession = true,
    int? expectedAuthEpoch,
    AccountCacheScope? accountScope,
    bool Function()? sessionStillValid,
  }) async {
    bool sessionEnded({String? forWallet}) => sessionStillValid != null
        ? !sessionStillValid()
        : accountScope != null
            ? !accountScope.isCurrent
            : _isStaleAuthEpoch(expectedAuthEpoch, forWallet: forWallet);

    final targetWallet = await _resolveWalletForRecovery(
      preferredWallet: walletAddress,
    );
    if (targetWallet == null || targetWallet.isEmpty) {
      return ManagedWalletReconnectOutcome.noWalletIdentity;
    }

    final eligible = await isManagedReconnectEligible();
    // An ended session asks nobody to connect by hand.
    if (sessionEnded()) return ManagedWalletReconnectOutcome.failed;
    if (!eligible) return ManagedWalletReconnectOutcome.manualConnectRequired;

    _lastError = null;
    _sessionPhase = WalletSessionPhase.restoring;
    notifyListeners();

    try {
      if (refreshBackendSession) {
        await _apiService.session
            .restoreStoredSession(allowRefresh: false)
            .timeout(const Duration(seconds: 4));
      }

      if (sessionEnded()) {
        return ManagedWalletReconnectOutcome.failed;
      }
      await setReadOnlyWalletIdentity(
        targetWallet,
        loadData: true,
        syncBackend: false,
        expectedAuthEpoch: accountScope == null && sessionStillValid == null
            ? expectedAuthEpoch
            : null,
        accountScope: accountScope,
        sessionStillValid: sessionStillValid,
      );
      // The identity load awaited the network: a session that ended meanwhile
      // is neither signed in nor reported as restored.
      if (sessionEnded(forWallet: targetWallet)) {
        return ManagedWalletReconnectOutcome.failed;
      }
      if (WalletUtils.equals(_currentWalletAddress, targetWallet) &&
          canTransact) {
        if (refreshBackendSession) {
          await ensureBackendSessionForActiveSigner(
            walletAddress: targetWallet,
            expectedAuthEpoch: expectedAuthEpoch,
          );
          if (sessionEnded(forWallet: targetWallet)) {
            return ManagedWalletReconnectOutcome.failed;
          }
        }
        _clearLastError();
        return ManagedWalletReconnectOutcome.signerRestored;
      }

      final mnemonic = await readCachedMnemonic();
      if (sessionEnded(forWallet: targetWallet)) {
        return ManagedWalletReconnectOutcome.failed;
      }
      final normalizedMnemonic = (mnemonic ?? '').trim();
      if (normalizedMnemonic.isEmpty) {
        _clearLastError();
        return ManagedWalletReconnectOutcome.manualConnectRequired;
      }

      if (!_solanaWalletService!.validateMnemonic(normalizedMnemonic)) {
        await clearCachedMnemonic();
        _clearLastError();
        return ManagedWalletReconnectOutcome.manualConnectRequired;
      }

      final derived =
          await _solanaWalletService.derivePreferredKeyPair(normalizedMnemonic);
      if (!WalletUtils.equals(derived.address, targetWallet)) {
        _walletLog(
          'managed reconnect: mnemonic wallet mismatch, preserving wallet identity',
        );
        _clearLastError();
        return ManagedWalletReconnectOutcome.manualConnectRequired;
      }

      if (sessionEnded(forWallet: targetWallet)) {
        return ManagedWalletReconnectOutcome.failed;
      }
      await importWalletFromMnemonic(
        normalizedMnemonic,
        preDerived: derived,
        markBackedUp: false,
        expectedAuthEpoch: accountScope == null && sessionStillValid == null
            ? expectedAuthEpoch
            : null,
        accountScope: accountScope,
        sessionStillValid: sessionStillValid,
      );
      if (sessionEnded(forWallet: targetWallet)) {
        return ManagedWalletReconnectOutcome.failed;
      }
      if (WalletUtils.equals(_currentWalletAddress, targetWallet) &&
          canTransact) {
        if (refreshBackendSession) {
          await ensureBackendSessionForActiveSigner(
            walletAddress: targetWallet,
            expectedAuthEpoch: expectedAuthEpoch,
          );
          if (sessionEnded(forWallet: targetWallet)) {
            return ManagedWalletReconnectOutcome.failed;
          }
        }
        _clearLastError();
        return ManagedWalletReconnectOutcome.signerRestored;
      }

      _clearLastError();
      return ManagedWalletReconnectOutcome.readOnlyRefreshed;
    } catch (e, stackTrace) {
      _walletLog('recoverManagedWalletSession failed: $e\n$stackTrace');
      _setLastError(e);
      return ManagedWalletReconnectOutcome.failed;
    } finally {
      if (_sessionPhase == WalletSessionPhase.restoring) {
        _sessionPhase = WalletSessionPhase.ready;
      }
      notifyListeners();
    }
  }

  Future<void> setMnemonicBackupRequired({
    bool required = true,
    String? walletAddress,
    int? expectedAuthEpoch,
    String? expectedAccountKey,
  }) async {
    if (_reportWalletUnavailable()) return;
    final targetWallet = (walletAddress ?? _currentWalletAddress ?? '').trim();
    if (targetWallet.isEmpty) return;
    bool ended() => _isStaleAuthEpoch(
          expectedAuthEpoch,
          forWallet: targetWallet,
          expectedAccountKey: expectedAccountKey,
        );
    if (ended()) return;

    final prefs = await SharedPreferences.getInstance();
    if (ended()) return;
    final requiredKey = _walletScopedPreferenceKey(
      prefix: PreferenceKeys.walletMnemonicBackupRequiredV1Prefix,
      walletAddress: targetWallet,
    );
    final backedUpKey = _walletScopedPreferenceKey(
      prefix: PreferenceKeys.walletMnemonicBackedUpV1Prefix,
      walletAddress: targetWallet,
    );

    await prefs.setBool(requiredKey, required);
    if (ended()) return;
    if (required) {
      await prefs.setBool(backedUpKey, false);
    }
    if (ended()) return;
    if (WalletUtils.equals(targetWallet, _currentWalletAddress)) {
      _mnemonicBackupRequiredForAuthority = required;
      notifyListeners();
    }
  }

  /// Marks a wallet as saved, and only the one whose phrase this device holds:
  /// throws [WalletRecoveryPhraseWalletMismatchException] for another wallet and
  /// [WalletRecoveryPhraseStorageException] when no phrase can be read.
  Future<bool> markMnemonicBackedUp({
    String? walletAddress,
    bool Function()? sessionStillValid,
  }) async {
    if (_reportWalletUnavailable()) return false;
    final targetWallet = (walletAddress ?? _currentWalletAddress ?? '').trim();
    if (targetWallet.isEmpty) return false;
    String? phrase;
    try {
      phrase = await readCachedMnemonicForWallet(targetWallet);
    } on WalletRecoveryPhraseWalletMismatchException {
      rethrow;
    } catch (_) {}
    if (phrase == null) throw const WalletRecoveryPhraseStorageException();
    return _markWalletSaved(targetWallet, sessionStillValid);
  }

  Future<bool> _markWalletSaved(
    String targetWallet,
    bool Function()? sessionStillValid,
  ) async {
    final prefs = await SharedPreferences.getInstance();
    final requiredKey = _walletScopedPreferenceKey(
      prefix: PreferenceKeys.walletMnemonicBackupRequiredV1Prefix,
      walletAddress: targetWallet,
    );
    final backedUpKey = _walletScopedPreferenceKey(
      prefix: PreferenceKeys.walletMnemonicBackedUpV1Prefix,
      walletAddress: targetWallet,
    );
    final wasRequired = prefs.getBool(requiredKey) ?? false;
    final wasBackedUp = prefs.getBool(backedUpKey) ?? false;
    bool current() => sessionStillValid?.call() ?? true;
    if (!current()) return false;

    Future<void> restorePreviousMarks() async {
      var restoredRequired = false;
      var restoredBackedUp = false;
      try {
        restoredRequired = await prefs.setBool(requiredKey, wasRequired);
      } catch (_) {}
      try {
        restoredBackedUp = await prefs.setBool(backedUpKey, wasBackedUp);
      } catch (_) {}
      if (!restoredRequired || !restoredBackedUp) {
        try {
          await prefs.setBool(requiredKey, true);
        } catch (_) {}
        if (WalletUtils.equals(targetWallet, _currentWalletAddress)) {
          _mnemonicBackupRequiredForAuthority = true;
        }
      }
    }

    try {
      if (!await prefs.setBool(requiredKey, false)) {
        await restorePreviousMarks();
        return false;
      }
      if (!current()) {
        await restorePreviousMarks();
        return false;
      }
      if (!await prefs.setBool(backedUpKey, true)) {
        await restorePreviousMarks();
        return false;
      }
      if (!current()) {
        await restorePreviousMarks();
        return false;
      }
    } catch (_) {
      await restorePreviousMarks();
      return false;
    }
    if (WalletUtils.equals(targetWallet, _currentWalletAddress)) {
      _linkCreation = null;
      _mnemonicBackupRequiredForAuthority = false;
      notifyListeners();
    }
    return true;
  }

  Future<bool> isMnemonicBackupRequired({String? walletAddress}) async {
    if (_reportWalletUnavailable()) return false;
    final targetWallet = (walletAddress ?? _currentWalletAddress ?? '').trim();
    if (targetWallet.isEmpty) return false;
    final required = await _readMnemonicBackupRequired(targetWallet) ||
        (WalletUtils.equals(targetWallet, _currentWalletAddress) &&
            _mnemonicBackupRequiredForAuthority);
    if (WalletUtils.equals(targetWallet, _currentWalletAddress)) {
      _mnemonicBackupRequiredForAuthority = required;
    }
    return required;
  }

  Future<bool> _readMnemonicBackupRequired(String targetWallet) async {
    final prefs = await SharedPreferences.getInstance();
    final requiredKey = _walletScopedPreferenceKey(
      prefix: PreferenceKeys.walletMnemonicBackupRequiredV1Prefix,
      walletAddress: targetWallet,
    );
    return prefs.getBool(requiredKey) ?? false;
  }

  Future<String?> _resolveBackupWalletAddress({String? walletAddress}) async {
    final explicitWallet = (walletAddress ?? '').trim();
    if (explicitWallet.isNotEmpty) return explicitWallet;
    final currentWallet = (_currentWalletAddress ?? '').trim();
    if (currentWallet.isNotEmpty) return currentWallet;
    final authenticatedWallet =
        (await _resolveAuthenticatedWalletAddress() ?? '').trim();
    if (authenticatedWallet.isNotEmpty) return authenticatedWallet;
    return _resolveWalletAddressFromPrefs();
  }

  Future<EncryptedWalletBackupDefinition?> refreshEncryptedWalletBackupStatus({
    String? walletAddress,
    bool notify = true,
  }) async {
    if (_reportWalletUnavailable()) return null;
    final walletAtStart = _currentWalletAddress;
    if (!AppConfig.isFeatureEnabled('encryptedWalletBackup')) {
      _clearEncryptedWalletBackupState();
      if (notify) notifyListeners();
      return null;
    }

    final targetWallet = (await _resolveBackupWalletAddress(
              walletAddress: walletAddress,
            ) ??
            '')
        .trim();
    if (targetWallet.isEmpty) {
      _clearEncryptedWalletBackupState();
      if (notify) notifyListeners();
      return null;
    }

    final request = _beginBackupWork(
      targetWallet,
      walletAtStart,
      notify: notify,
    );
    if (request >= 0) {
      (_encryptedBackupRefreshesByWallet[_backupWalletKey(targetWallet)] ??=
              <int>{})
          .add(request);
    }
    bool stands() =>
        request > _encryptedWalletBackupSettled &&
        _backupAnswerStands(targetWallet, walletAtStart);
    void settle(EncryptedWalletBackupDefinition? definition) {
      if (!stands()) return;
      _encryptedWalletBackupSettled = request;
      _setEncryptedWalletBackupDefinition(definition);
    }

    try {
      final definition = await _apiService.recovery.getEncryptedWalletBackup(
        walletAddress: targetWallet,
      );
      settle(definition);
      return definition;
    } on BackendApiRequestException catch (e) {
      if (e.statusCode == 404) {
        settle(null);
        return null;
      }
      if (stands()) _encryptedWalletBackupError = e.toString();
      rethrow;
    } catch (e) {
      if (stands()) _encryptedWalletBackupError = e.toString();
      rethrow;
    } finally {
      if (request >= 0) _finishBackupRefresh(targetWallet, request);
      final wasLoading = _encryptedWalletBackupLoading;
      if (request == _encryptedWalletBackupRequest) {
        _encryptedWalletBackupLoading = false;
      }
      if (notify || wasLoading) notifyListeners();
    }
  }

  Future<EncryptedWalletBackupDefinition?> getEncryptedWalletBackup({
    String? walletAddress,
    bool refresh = false,
  }) async {
    if (_reportWalletUnavailable()) return null;
    final targetWallet = (await _resolveBackupWalletAddress(
              walletAddress: walletAddress,
            ) ??
            '')
        .trim();
    if (targetWallet.isEmpty) return null;

    final cached = _encryptedWalletBackupDefinition;
    if (!refresh &&
        cached != null &&
        WalletUtils.equals(cached.walletAddress, targetWallet)) {
      return cached;
    }

    return refreshEncryptedWalletBackupStatus(walletAddress: targetWallet);
  }

  Future<void> _refreshBackupStatusAfterRestore(String walletAddress) async {
    try {
      await refreshEncryptedWalletBackupStatus(walletAddress: walletAddress);
    } catch (_) {
      // The request owns its version-aware error state. The restored signer
      // remains usable even when its status refresh fails.
    }
  }

  Future<EncryptedWalletBackupDefinition?> createEncryptedWalletBackup({
    required String recoveryPassword,
    String? walletAddress,
    String? mnemonic,
  }) async {
    if (_reportWalletUnavailable()) return null;
    final walletAtStart = _currentWalletAddress;
    final targetWallet = (await _resolveBackupWalletAddress(
              walletAddress: walletAddress,
            ) ??
            '')
        .trim();
    if (targetWallet.isEmpty) {
      throw const EncryptedWalletBackupException(
        'No wallet is available for backup.',
      );
    }

    final effectiveMnemonic =
        (mnemonic ?? await readCachedMnemonicForWallet(targetWallet))?.trim() ??
            '';
    if (effectiveMnemonic.isEmpty) {
      throw const EncryptedWalletBackupException(
        'This device does not have the recovery phrase cached.',
        problem: WalletBackupProblem.noPhrase,
      );
    }

    if (_backupAnswerStands(targetWallet, walletAtStart)) {
      _encryptedWalletBackupError = null;
    }
    final work = _beginBackupWork(targetWallet, walletAtStart);
    try {
      final definition =
          await _encryptedWalletBackupService!.buildEncryptedBackupDefinition(
        walletAddress: targetWallet,
        mnemonic: effectiveMnemonic,
        recoveryPassword: recoveryPassword,
      );
      final savedDefinition =
          await _apiService.recovery.putEncryptedWalletBackup(definition);
      if (_backupAnswerStands(targetWallet, walletAtStart)) {
        // A read that began before this was saved would bring back the past.
        _encryptedWalletBackupSettled = ++_encryptedWalletBackupRequest;
        _setEncryptedWalletBackupDefinition(savedDefinition);
      }
      return savedDefinition;
    } catch (e) {
      if (_backupAnswerStands(targetWallet, walletAtStart) &&
          !isRecentSignInRequired(e)) {
        _encryptedWalletBackupError = e.toString();
      }
      rethrow;
    } finally {
      if (work == _encryptedWalletBackupRequest ||
          _backupAnswerStands(targetWallet, walletAtStart)) {
        _encryptedWalletBackupLoading = false;
      }
      notifyListeners();
    }
  }

  @protected
  Future<String> decryptEncryptedWalletBackupMnemonic({
    required EncryptedWalletBackupDefinition backupDefinition,
    required String recoveryPassword,
    required String expectedWalletAddress,
  }) {
    if (_reportWalletUnavailable()) return Future<String>.value('');
    return _encryptedWalletBackupService!.decryptMnemonic(
      backupDefinition: backupDefinition,
      recoveryPassword: recoveryPassword,
      expectedWalletAddress: expectedWalletAddress,
    );
  }

  @protected
  Future<void> emitWalletBackupEventBestEffort({
    required String walletAddress,
    required String eventType,
  }) async {
    if (_reportWalletUnavailable()) return;
    try {
      await _apiService.recovery.emitBackupEvent(
        walletAddress: walletAddress,
        eventType: eventType,
      );
    } catch (e) {
      _walletLog(
        'emitWalletBackupEventBestEffort failed for $eventType: $e',
      );
    }
  }

  Future<String?> verifyEncryptedWalletBackup({
    required String recoveryPassword,
    String? walletAddress,
    bool emitSecurityEvent = true,
  }) async {
    if (_reportWalletUnavailable()) return null;
    final walletAtStart = _currentWalletAddress;
    final targetWallet = (await _resolveBackupWalletAddress(
              walletAddress: walletAddress,
            ) ??
            '')
        .trim();
    final definition = await getEncryptedWalletBackup(
      walletAddress: targetWallet,
      refresh: true,
    );
    if (definition == null) {
      throw const EncryptedWalletBackupException(
        'No encrypted backup is configured for this wallet.',
        problem: WalletBackupProblem.noBackup,
      );
    }

    final work = _beginBackupWork(targetWallet, walletAtStart);
    try {
      final mnemonic = await decryptEncryptedWalletBackupMnemonic(
        backupDefinition: definition,
        recoveryPassword: recoveryPassword,
        expectedWalletAddress: targetWallet,
      );
      // Only the backup that was opened counts as verified: it may have been
      // deleted or replaced while its phrase was being read.
      final held = _encryptedWalletBackupDefinition;
      if (held != null &&
          WalletUtils.equals(held.walletAddress, targetWallet) &&
          held.mnemonicCiphertext == definition.mnemonicCiphertext &&
          _backupAnswerStands(targetWallet, walletAtStart)) {
        _setEncryptedWalletBackupDefinition(
          held.copyWith(lastVerifiedAt: DateTime.now()),
        );
      }
      if (emitSecurityEvent) {
        await emitWalletBackupEventBestEffort(
          walletAddress: targetWallet,
          eventType: 'backup_verified',
        );
      }
      return mnemonic;
    } catch (e) {
      if (_backupAnswerStands(targetWallet, walletAtStart)) {
        _encryptedWalletBackupError = e.toString();
      }
      rethrow;
    } finally {
      if (work == _encryptedWalletBackupRequest ||
          _backupAnswerStands(targetWallet, walletAtStart)) {
        _encryptedWalletBackupLoading = false;
      }
      notifyListeners();
    }
  }

  Future<void> deleteEncryptedWalletBackup({String? walletAddress}) async {
    if (_reportWalletUnavailable()) return;
    final walletAtStart = _currentWalletAddress;
    final targetWallet = (await _resolveBackupWalletAddress(
              walletAddress: walletAddress,
            ) ??
            '')
        .trim();
    if (targetWallet.isEmpty) {
      throw const EncryptedWalletBackupException(
        'No wallet is available for backup deletion.',
      );
    }

    if (_backupAnswerStands(targetWallet, walletAtStart)) {
      _encryptedWalletBackupError = null;
    }
    final work = _beginBackupWork(targetWallet, walletAtStart);
    try {
      await _apiService.recovery.deleteEncryptedWalletBackup(
        walletAddress: targetWallet,
      );
      if (_backupAnswerStands(targetWallet, walletAtStart)) {
        // A read that began before the deletion would bring the backup back.
        _encryptedWalletBackupSettled = ++_encryptedWalletBackupRequest;
        _setEncryptedWalletBackupDefinition(null);
      }
      if (WalletUtils.equals(_currentWalletAddress, targetWallet) &&
          hasSigner) {
        await setMnemonicBackupRequired(
          required: true,
          walletAddress: targetWallet,
        );
      }
    } catch (e) {
      if (_backupAnswerStands(targetWallet, walletAtStart) &&
          !isRecentSignInRequired(e)) {
        _encryptedWalletBackupError = e.toString();
      }
      rethrow;
    } finally {
      if (work == _encryptedWalletBackupRequest ||
          _backupAnswerStands(targetWallet, walletAtStart)) {
        _encryptedWalletBackupLoading = false;
      }
      notifyListeners();
    }
  }

  Future<bool> authenticateEncryptedWalletBackupPasskey({
    String? walletAddress,
  }) async {
    if (_reportWalletUnavailable()) return false;
    if (!AppConfig.isFeatureEnabled('walletBackupPasskeyWeb') || !kIsWeb) {
      return true;
    }

    final targetWallet = (await _resolveBackupWalletAddress(
              walletAddress: walletAddress,
            ) ??
            '')
        .trim();
    if (targetWallet.isEmpty) return false;

    final definition = await getEncryptedWalletBackup(
      walletAddress: targetWallet,
      refresh: true,
    );
    if (definition == null) return false;
    if (definition.passkeys.isEmpty) return true;

    final supported = await isWalletBackupPasskeySupported();
    if (!supported) {
      throw const EncryptedWalletBackupException(
        'Passkeys are not available in this browser.',
        problem: WalletBackupProblem.passkeys,
      );
    }

    final options = await _apiService.recovery.getPasskeyAuthOptions(
      walletAddress: targetWallet,
    );
    final assertion = await getWalletBackupPasskeyAssertion(options);
    await _apiService.recovery.verifyPasskeyAuth(
      walletAddress: targetWallet,
      responsePayload: withoutPrfOutput(assertion),
    );
    await refreshEncryptedWalletBackupStatus(walletAddress: targetWallet);
    return true;
  }

  Future<bool> restoreSignerFromEncryptedWalletBackupPasskey({
    String? walletAddress,
    int? expectedAuthEpoch,
    AccountCacheScope? accountScope,
    bool Function()? sessionStillValid,
  }) async {
    if (_reportWalletUnavailable()) return false;
    if (!AppConfig.isFeatureEnabled('walletBackupPasskeyWeb') || !kIsWeb) {
      return false;
    }

    final restoreEpoch = expectedAuthEpoch ?? _apiService.authSessionEpoch;
    bool stillCurrent() =>
        sessionStillValid?.call() ??
        (accountScope?.isCurrent ??
            !_isStaleAuthEpoch(restoreEpoch, forWallet: walletAddress));
    void ensureCurrent() {
      if (!stillCurrent()) {
        throw StateError('Authentication request belongs to an ended session');
      }
    }

    ensureCurrent();
    final targetWallet = (await _resolveBackupWalletAddress(
              walletAddress: walletAddress,
            ) ??
            '')
        .trim();
    ensureCurrent();
    if (targetWallet.isEmpty) return false;

    _walletBackupRecoveryInProgress = true;
    _encryptedWalletBackupError = null;
    notifyListeners();
    try {
      final definition = await getEncryptedWalletBackup(
        walletAddress: targetWallet,
        refresh: true,
      );
      ensureCurrent();
      if (definition == null || definition.passkeys.isEmpty) {
        return false;
      }

      final capability = await getPasskeyCapability();
      ensureCurrent();
      if (capability == PasskeyCapability.unsupported) {
        throw const EncryptedWalletBackupException(
          'Passkeys are not available in this browser.',
          problem: WalletBackupProblem.passkeys,
        );
      }
      if (!capability.maySupportWalletRecovery) {
        throw const EncryptedWalletBackupException(
          'Passkey recovery is not available on this device.',
          problem: WalletBackupProblem.passkeys,
        );
      }

      final options = await _apiService.recovery.getPasskeyRecoverOptions(
        walletAddress: targetWallet,
      );
      ensureCurrent();
      final assertion = await getWalletBackupPasskeyRecoveryAssertion(options);
      ensureCurrent();
      if (!assertion.verified || assertion.response == null) {
        throw EncryptedWalletBackupException(
          assertion.error?.toString() ?? 'Passkey recovery was cancelled.',
        );
      }
      if (!assertion.prfSupported ||
          (assertion.prfOutputBase64 ?? '').trim().isEmpty) {
        throw const EncryptedWalletBackupException(
          'Passkey recovery is not available on this device.',
          problem: WalletBackupProblem.passkeys,
        );
      }
      final verifyResponse = await _apiService.recovery.verifyPasskeyRecover(
        walletAddress: targetWallet,
        responsePayload: withoutPrfOutput(assertion.response!),
      );
      ensureCurrent();

      if (verifyResponse['verified'] != true) {
        return false;
      }

      final credentialId = (assertion.credentialId ?? '').trim();
      final recovery = options['recovery'];
      final materials = recovery is Map ? recovery['materials'] : null;
      Map<String, dynamic>? material;
      if (materials is List) {
        for (final item in materials.whereType<Map>()) {
          final mapped = Map<String, dynamic>.from(item);
          if ((mapped['credentialId'] ?? '').toString().trim() ==
              credentialId) {
            material = mapped;
            break;
          }
        }
      }
      if (material == null) {
        throw const EncryptedWalletBackupException(
          'Passkey recovery material was not returned for this credential.',
        );
      }

      final mnemonic = await _walletPasskeyCryptoService.unwrapMnemonic(
        encryptedWrappedRecoveryKey:
            (material['encryptedWrappedRecoveryKey'] ?? '').toString(),
        encryptedWrappedRecoveryKeyNonce:
            (material['encryptedWrappedRecoveryKeyNonce'] ?? '').toString(),
        prfOutputBase64: assertion.prfOutputBase64!,
        walletAddress: targetWallet,
        credentialId: credentialId,
        backupVersion: (material['backupVersion'] as num?)?.toInt() ?? 1,
        wrappingAlgorithm: (material['wrappingAlgorithm'] ?? '').toString(),
      );
      ensureCurrent();
      final derived = await _solanaWalletService!.derivePreferredKeyPair(
        mnemonic,
      );
      ensureCurrent();
      if (!WalletUtils.equals(derived.address, targetWallet)) {
        throw const EncryptedWalletBackupException(
          'The imported recovery phrase does not match this account wallet.',
        );
      }
      await importWalletFromMnemonic(
        mnemonic,
        preDerived: derived,
        markBackedUp: false,
        expectedAuthEpoch: accountScope == null && sessionStillValid == null
            ? restoreEpoch
            : null,
        accountScope: accountScope,
        sessionStillValid: stillCurrent,
      );
      ensureCurrent();
      await _refreshBackupStatusAfterRestore(targetWallet);
      ensureCurrent();
      await emitWalletBackupEventBestEffort(
        walletAddress: targetWallet,
        eventType: 'backup_restored',
      );
      ensureCurrent();
      return WalletUtils.equals(_currentWalletAddress, targetWallet) &&
          hasSigner;
    } catch (e) {
      _encryptedWalletBackupError = e.toString();
      rethrow;
    } finally {
      _walletBackupRecoveryInProgress = false;
      notifyListeners();
    }
  }

  Future<WalletBackupPasskeyDefinition?> enrollEncryptedWalletBackupPasskey({
    required String nickname,
    String? walletAddress,
  }) async {
    if (_reportWalletUnavailable()) return null;
    if (!AppConfig.isFeatureEnabled('walletBackupPasskeyWeb') || !kIsWeb) {
      throw const EncryptedWalletBackupException(
        'Passkeys are only available on web.',
        problem: WalletBackupProblem.passkeys,
      );
    }

    final targetWallet = (await _resolveBackupWalletAddress(
              walletAddress: walletAddress,
            ) ??
            '')
        .trim();
    if (targetWallet.isEmpty) {
      throw const EncryptedWalletBackupException(
        'No wallet is available for passkey enrollment.',
      );
    }

    final mnemonic =
        (await readCachedMnemonicForWallet(targetWallet) ?? '').trim();
    if (mnemonic.isEmpty) {
      throw const EncryptedWalletBackupException(
        'Recovery phrase is not available locally for passkey setup.',
        problem: WalletBackupProblem.noPhrase,
      );
    }

    final capability = await getPasskeyCapability();
    if (capability == PasskeyCapability.unsupported) {
      throw const EncryptedWalletBackupException(
        'Passkeys are not available in this browser.',
        problem: WalletBackupProblem.passkeys,
      );
    }
    if (!capability.maySupportWalletRecovery) {
      throw const EncryptedWalletBackupException(
        'Passkey recovery is not available on this device.',
        problem: WalletBackupProblem.passkeys,
      );
    }

    final options = await _apiService.recovery.getPasskeyRegistrationOptions(
      walletAddress: targetWallet,
      nickname: nickname,
    );
    final credential = await createWalletBackupPasskeyCredential(options);
    final extensions = credential['clientExtensionResults'];
    final prf = extensions is Map ? extensions['prf'] : null;
    final prfMap = prf is Map ? prf : const <String, dynamic>{};
    final prfOutputBase64 = (prfMap['first'] ?? '').toString().trim();
    if (prfOutputBase64.isEmpty) {
      throw const EncryptedWalletBackupException(
        'Passkey recovery is not available on this device.',
        problem: WalletBackupProblem.passkeys,
      );
    }
    final wrapped = await _walletPasskeyCryptoService.wrapMnemonic(
      mnemonic: mnemonic,
      prfOutputBase64: prfOutputBase64,
      walletAddress: targetWallet,
      credentialId: (credential['id'] ?? credential['rawId'] ?? '').toString(),
      backupVersion: 1,
    );
    final prfOptions = options['prf'];
    final prfSalt =
        prfOptions is Map ? (prfOptions['salt'] ?? '').toString() : '';
    final verifyResponse = await _apiService.recovery.verifyPasskeyRegistration(
      walletAddress: targetWallet,
      nickname: nickname,
      responsePayload: withoutPrfOutput(credential),
      encryptedWrappedRecoveryKey: wrapped.encryptedWrappedRecoveryKey,
      encryptedWrappedRecoveryKeyNonce:
          wrapped.encryptedWrappedRecoveryKeyNonce,
      prfSalt: prfSalt,
      wrappingAlgorithm: wrapped.wrappingAlgorithm,
      prfSupported: true,
    );
    await refreshEncryptedWalletBackupStatus(walletAddress: targetWallet);

    final passkeyPayload = verifyResponse['passkey'] is Map<String, dynamic>
        ? verifyResponse['passkey'] as Map<String, dynamic>
        : verifyResponse;
    return WalletBackupPasskeyDefinition.fromJson(passkeyPayload);
  }

  Future<bool> registerWalletPasskeyRecovery({String? walletAddress}) async {
    if (_reportWalletUnavailable()) return false;
    final label = kIsWeb ? 'This browser' : 'This device';
    final passkey = await enrollEncryptedWalletBackupPasskey(
      nickname: label,
      walletAddress: walletAddress,
    );
    return passkey != null;
  }

  Future<WalletPasskeyRecoveryStatus?> refreshWalletPasskeyRecoveryStatus({
    String? walletAddress,
  }) async {
    if (_reportWalletUnavailable()) return null;
    final targetWallet = (await _resolveBackupWalletAddress(
              walletAddress: walletAddress,
            ) ??
            '')
        .trim();
    if (targetWallet.isEmpty) {
      return const WalletPasskeyRecoveryStatus(
        walletAddress: '',
        exists: false,
        prfSupported: false,
        credentialCount: 0,
        prfCredentialCount: 0,
      );
    }
    final status = await _apiService.recovery.getPasskeyRecoveryStatus(
      walletAddress: targetWallet,
    );
    return WalletPasskeyRecoveryStatus.fromJson(status);
  }

  Future<List<WalletBackupPasskeyDefinition>> getWalletRecoveryPasskeys({
    String? walletAddress,
  }) async {
    final currentWallet = (_currentWalletAddress ?? '').trim();
    final askedWallet = (walletAddress ?? '').trim();
    // Work for the wallet before may end late: its list is not wanted any more
    // and outdates nothing that is read for the one shown.
    if (askedWallet.isNotEmpty &&
        currentWallet.isNotEmpty &&
        !WalletUtils.equals(askedWallet, currentWallet)) {
      return const [];
    }
    final requestEpoch = ++_walletRecoveryPasskeyRequestEpoch;
    _walletRecoveryPasskeyLoading = true;
    if (currentWallet.isNotEmpty) {
      _walletRecoveryPasskeyWallet = currentWallet;
    }
    notifyListeners();

    if (_reportWalletUnavailable()) {
      _walletRecoveryPasskeys = const [];
      _walletRecoveryPasskeyError = null;
      _walletRecoveryPasskeyLoading = false;
      notifyListeners();
      return const [];
    }

    String? targetWallet;
    try {
      targetWallet = (await _resolveBackupWalletAddress(
                walletAddress: walletAddress,
              ) ??
              '')
          .trim();
      if (targetWallet.isEmpty) {
        if (requestEpoch == _walletRecoveryPasskeyRequestEpoch) {
          _walletRecoveryPasskeyWallet = null;
          _walletRecoveryPasskeys = const [];
          _walletRecoveryPasskeyError = null;
        }
        return const [];
      }

      _walletRecoveryPasskeyWallet = targetWallet;
      final passkeys = await _apiService.getWalletRecoveryPasskeys(
        walletAddress: targetWallet,
      );
      if (requestEpoch != _walletRecoveryPasskeyRequestEpoch ||
          !WalletUtils.equals(targetWallet, _currentWalletAddress)) {
        return const [];
      }
      _walletRecoveryPasskeys = passkeys;
      _walletRecoveryPasskeyError = null;
      return passkeys;
    } catch (error) {
      final stillAsked = requestEpoch == _walletRecoveryPasskeyRequestEpoch &&
          (targetWallet == null ||
              WalletUtils.equals(targetWallet, _currentWalletAddress));
      // The server does not offer this list to the session (switched off, or a
      // sign-in without the wallet's signature): there is nothing to manage and
      // nothing failed.
      if (error is BackendApiRequestException && error.statusCode == 403) {
        if (stillAsked) {
          _walletRecoveryPasskeys = const [];
          _walletRecoveryPasskeyError = null;
        }
        return const [];
      }
      if (stillAsked) _walletRecoveryPasskeyError = error;
      rethrow;
    } finally {
      if (requestEpoch == _walletRecoveryPasskeyRequestEpoch) {
        _walletRecoveryPasskeyLoading = false;
        notifyListeners();
      }
    }
  }

  Future<List<WalletBackupPasskeyDefinition>>
      revokeEncryptedWalletBackupPasskey(
    String passkeyId, {
    String? walletAddress,
  }) async {
    if (_reportWalletUnavailable()) {
      return const <WalletBackupPasskeyDefinition>[];
    }
    final normalizedPasskeyId = passkeyId.trim();
    if (normalizedPasskeyId.isEmpty) {
      throw const EncryptedWalletBackupException('Passkey id is required.');
    }

    final walletAtStart = _currentWalletAddress;
    final targetWallet = (await _resolveBackupWalletAddress(
              walletAddress: walletAddress,
            ) ??
            '')
        .trim();
    if (targetWallet.isEmpty) {
      throw const EncryptedWalletBackupException(
        'No wallet is available for passkey deletion.',
      );
    }

    final work = _beginBackupWork(targetWallet, walletAtStart);
    try {
      final result = await _apiService.recovery.revokeWalletRecoveryPasskey(
        id: normalizedPasskeyId,
        walletAddress: targetWallet,
      );

      final rawPasskeys = result['passkeys'] ?? result['credentials'];
      if (rawPasskeys is List &&
          _encryptedWalletBackupDefinition != null &&
          WalletUtils.equals(
            _encryptedWalletBackupDefinition!.walletAddress,
            targetWallet,
          )) {
        final passkeys = rawPasskeys
            .whereType<Map>()
            .map((item) => WalletBackupPasskeyDefinition.fromJson(
                  Map<String, dynamic>.from(item),
                ))
            .toList(growable: false);
        _setEncryptedWalletBackupDefinition(
          _encryptedWalletBackupDefinition!.copyWith(passkeys: passkeys),
        );
      }

      try {
        await refreshEncryptedWalletBackupStatus(
          walletAddress: targetWallet,
          notify: false,
        );
      } catch (_) {
        // Keep the successful delete. The definition refresh owns its error
        // state and must not prevent the independent credential-list refresh.
      }
      try {
        await getWalletRecoveryPasskeys(walletAddress: targetWallet);
      } catch (_) {
        // The deletion succeeded. A later list read has its own visible retry
        // state and must not turn a completed removal into a failed removal.
      }
      return walletRecoveryPasskeys;
    } catch (e) {
      if (_backupAnswerStands(targetWallet, walletAtStart)) {
        _encryptedWalletBackupError = e.toString();
      }
      rethrow;
    } finally {
      if (work == _encryptedWalletBackupRequest ||
          _backupAnswerStands(targetWallet, walletAtStart)) {
        _encryptedWalletBackupLoading = false;
      }
      notifyListeners();
    }
  }

  Future<bool> restoreSignerFromEncryptedWalletBackup({
    required String recoveryPassword,
    String? walletAddress,
    int? expectedAuthEpoch,
    AccountCacheScope? accountScope,
    bool Function()? sessionStillValid,
  }) async {
    if (_reportWalletUnavailable()) return false;
    final restoreEpoch = expectedAuthEpoch ?? _apiService.authSessionEpoch;
    bool stillCurrent() =>
        sessionStillValid?.call() ??
        (accountScope?.isCurrent ??
            !_isStaleAuthEpoch(restoreEpoch, forWallet: walletAddress));
    void ensureCurrent() {
      if (!stillCurrent()) {
        throw StateError('Authentication request belongs to an ended session');
      }
    }

    ensureCurrent();
    final targetWallet = (await _resolveBackupWalletAddress(
              walletAddress: walletAddress,
            ) ??
            '')
        .trim();
    ensureCurrent();
    if (targetWallet.isEmpty) return false;

    _walletBackupRecoveryInProgress = true;
    _encryptedWalletBackupError = null;
    notifyListeners();
    try {
      final mnemonic = await verifyEncryptedWalletBackup(
        recoveryPassword: recoveryPassword,
        walletAddress: targetWallet,
        emitSecurityEvent: false,
      );
      ensureCurrent();
      if (mnemonic == null) return false;
      final derived = await _solanaWalletService!.derivePreferredKeyPair(
        mnemonic,
      );
      ensureCurrent();
      if (!WalletUtils.equals(derived.address, targetWallet)) {
        throw const EncryptedWalletBackupException(
          'Encrypted backup does not match the selected wallet.',
        );
      }
      await importWalletFromMnemonic(
        mnemonic,
        preDerived: derived,
        markBackedUp: false,
        expectedAuthEpoch: accountScope == null && sessionStillValid == null
            ? restoreEpoch
            : null,
        accountScope: accountScope,
        sessionStillValid: stillCurrent,
      );
      ensureCurrent();
      await _refreshBackupStatusAfterRestore(targetWallet);
      ensureCurrent();
      await emitWalletBackupEventBestEffort(
        walletAddress: targetWallet,
        eventType: 'backup_restored',
      );
      ensureCurrent();
      return WalletUtils.equals(_currentWalletAddress, targetWallet) &&
          hasSigner;
    } catch (e) {
      _encryptedWalletBackupError = e.toString();
      rethrow;
    } finally {
      _walletBackupRecoveryInProgress = false;
      notifyListeners();
    }
  }

  Future<void> _clearPersistedWalletIdentity() async {
    final prefs = await SharedPreferences.getInstance();
    for (final key in const <String>[
      'wallet_address',
      'walletAddress',
      'wallet',
      'has_wallet',
    ]) {
      await prefs.remove(key);
    }
  }

  Future<String?> _resolveAuthenticatedWalletAddress() async {
    final authenticatedWallet =
        (_apiService.getCurrentAuthWalletAddress() ?? '').trim();
    return authenticatedWallet.isEmpty ? null : authenticatedWallet;
  }

  Future<String?> _pendingLinkWalletForAccount(String accountKey) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final marker =
          (prefs.getString(PreferenceKeys.linkWalletMadeForV1) ?? '').trim();
      if (marker.isEmpty) return '';
      final separator = marker.indexOf('|');
      if (separator <= 0 || separator == marker.length - 1) return null;
      final wallet = marker.substring(0, separator).trim();
      final owner = marker.substring(separator + 1).trim();
      return owner == accountKey ? wallet : '';
    } catch (_) {
      return null;
    }
  }

  /// Another account has taken over. The wallet loaded for the earlier one
  /// signs nothing more until the wallet of this account is known. A session
  /// that names the loaded wallet has already said so.
  void _holdWalletOfEarlierAccount() {
    final loaded = (_currentWalletAddress ?? '').trim();
    if (loaded.isEmpty || _sessionWalletAuthorityBlocked) return;
    final named = (_apiService.getCurrentAuthWalletAddress() ?? '').trim();
    if (WalletUtils.equals(named, loaded)) return;
    _sessionWalletAuthorityBlocked = true;
    notifyListeners();
  }

  /// Applies the wallet fact for the authenticated account in one place.
  /// An unknown answer makes the previous signer unusable but keeps its
  /// identity and recovery material. A known walletless account retires the
  /// previous wallet while preserving a wallet made for this account to link.
  Future<void> applyAuthenticatedWalletResolution({
    required bool walletKnown,
    String? walletAddress,
    String? accountKey,
    bool loadWalletData = false,
    bool Function()? sessionStillValid,
  }) async {
    if (_reportWalletUnavailable()) return;
    final normalizedAccountKey = (accountKey ?? '').trim();
    final normalizedWallet = (walletAddress ?? '').trim();
    final expectedAuthEpoch = _apiService.authSessionEpoch;
    bool sessionCurrent() =>
        expectedAuthEpoch == _apiService.authSessionEpoch &&
        _apiService.hasAuthSession &&
        !_apiService.hasPendingAccountSwitch &&
        (sessionStillValid?.call() ??
            (normalizedAccountKey.isEmpty
                ? _apiService.hasAuthSession
                : _apiService.isSessionOfAccount(normalizedAccountKey)));
    bool accountWalletLinkIsActive() =>
        _suppressAccountLinkIdentityPersistence ||
        _accountLinkPhase == WalletAccountLinkPhase.inProgress;

    if (!sessionCurrent() || accountWalletLinkIsActive()) return;
    if (!walletKnown) {
      _sessionWalletAuthorityBlocked = true;
      notifyListeners();
      return;
    }
    if (normalizedWallet.isNotEmpty) {
      await setReadOnlyWalletIdentity(
        normalizedWallet,
        loadData: loadWalletData,
        syncBackend: false,
        expectedAuthEpoch: expectedAuthEpoch,
        expectedAccountKey: normalizedAccountKey,
        sessionStillValid: sessionCurrent,
      );
      return;
    }

    // A walletless answer needs an account key to check the pending-link owner.
    // Without one, preserve the identity and fail closed on signing.
    _sessionWalletAuthorityBlocked = true;
    notifyListeners();
    if (normalizedAccountKey.isEmpty) return;

    await _apiService.withAuthSessionLease(expectedAuthEpoch, () async {
      if (!sessionCurrent() || accountWalletLinkIsActive()) return;
      final pendingWallet =
          await _pendingLinkWalletForAccount(normalizedAccountKey);
      if (!sessionCurrent() ||
          accountWalletLinkIsActive() ||
          pendingWallet == null) {
        return;
      }

      final pending = pendingWallet.trim();
      final currentWallet = (_currentWalletAddress ?? '').trim();
      if (pending.isNotEmpty && WalletUtils.equals(currentWallet, pending)) {
        // This is the local wallet made for this account. Keep its signer and
        // phrase available until the account-link step finishes.
        _sessionWalletAuthorityBlocked = false;
        notifyListeners();
        return;
      }

      final activeSigner = (_solanaWalletService!.activePublicKey ?? '').trim();
      final externalSigner = (_externalSignerAddress ?? '').trim();
      final preserveLocalPending =
          pending.isNotEmpty && WalletUtils.equals(activeSigner, pending);
      final preserveExternalPending =
          pending.isNotEmpty && WalletUtils.equals(externalSigner, pending);
      if (!preserveLocalPending) {
        _solanaWalletService.clearActiveKeyPair();
      }
      if (!preserveExternalPending) {
        await clearExternalSigner(notify: false);
      }
      _currentWalletAddress =
          preserveLocalPending || preserveExternalPending ? pending : null;
      SolanaWalletConnectService.instance
          .updateActiveWalletAddress(_currentWalletAddress);
      _wallet = null;
      _clearAccountData();
      _cachedDerivedCandidate = null;
      _clearEncryptedWalletBackupState();
      _mnemonicBackupRequiredForAuthority = false;
      _cancelImportRetry();
      _importRetryAttempts = 0;
      _apiService.setPreferredWalletAddress(null, persist: false);
      try {
        await _clearPersistedWalletIdentity();
      } catch (e) {
        _walletLog(
          'applyAuthenticatedWalletResolution: failed to clear old identity: ${e.runtimeType}',
        );
      }
      if (!sessionCurrent()) return;
      _sessionWalletAuthorityBlocked =
          !(preserveLocalPending || preserveExternalPending);
      _sessionPhase = WalletSessionPhase.ready;
      _clearLastError();
      notifyListeners();
    });
  }

  Future<bool> restoreAccountShellFromBackend({
    bool allowRefresh = true,
    bool loadWalletData = true,
  }) async {
    if (_accountLinkPhase != WalletAccountLinkPhase.inProgress &&
        !_suppressAccountLinkIdentityPersistence) {
      _resetAccountWalletLinkPhase();
      notifyListeners();
    }
    final restored = await _apiService.session.restoreStoredSession(
      allowRefresh: allowRefresh,
    );
    if (!AppConfig.web3Enabled) {
      // Preserve the account session while leaving wallet identity empty in
      // the store profile.
      notifyListeners();
      return restored.hasBackendSession;
    }
    var accountWallet = (restored.walletAddress ?? '').trim();
    final accountKey = _apiService.authAccountKey;
    var walletKnown = accountWallet.isNotEmpty;
    if (restored.hasBackendSession &&
        accountKey.isNotEmpty &&
        accountWallet.isEmpty) {
      final profileWallet = await readAccountWallet();
      if (profileWallet != null) {
        accountWallet = profileWallet.trim();
        walletKnown = true;
      }
    }
    if (restored.hasBackendSession) {
      await applyAuthenticatedWalletResolution(
        walletKnown: walletKnown,
        walletAddress: accountWallet,
        accountKey: accountKey,
        loadWalletData: loadWalletData,
      );
    }
    return restored.hasBackendSession;
  }

  Future<void> clearAccountShell() async {
    _clearAccountShellState();
    notifyListeners();
  }

  void _clearAccountShellState() {
    _resetAccountWalletLinkPhase();
  }

  /// Commits a wallet identity that has ALREADY been verified as linked to
  /// the authenticated account (`/api/auth/bind-wallet` followed by an
  /// `/api/profiles/me` check confirming the same users.id owns the wallet).
  ///
  /// This is the only provider entry point account-link flows may use after a
  /// verified bind. It updates local identity state and prefs only. It never:
  ///  * loads wallet data or syncs backend data (no `_loadData` /
  ///    `_syncBackendData`, so no `registerWalletBootstrap`),
  ///  * calls `ensureBackendSessionForActiveSigner` or any wallet
  ///    login/register endpoint,
  ///  * creates a profile, or
  ///  * replaces the account auth token.
  Future<void> commitVerifiedAccountLinkedWalletIdentity(
    String walletAddress, {
    bool persist = true,
    bool notify = true,
    bool Function()? shouldCommit,
    bool updatePreferredWallet = true,
  }) async {
    if (_reportWalletUnavailable()) return;
    final sanitized = walletAddress.trim();
    if (sanitized.isEmpty) return;

    if (shouldCommit != null && !shouldCommit()) return;
    final backupRequired = await _readMnemonicBackupRequired(sanitized);
    if (shouldCommit != null && !shouldCommit()) return;

    _currentWalletAddress = sanitized;
    _mnemonicBackupRequiredForAuthority = backupRequired;
    _sessionWalletAuthorityBlocked = false;
    SolanaWalletConnectService.instance.updateActiveWalletAddress(sanitized);

    if (persist) {
      try {
        await _persistWalletIdentity(sanitized);
      } catch (e) {
        _walletLog(
            'commitVerifiedAccountLinkedWalletIdentity: persist failed: $e');
      }
    }
    if (updatePreferredWallet) _setPreferredWalletForIdentity(sanitized);

    _sessionPhase = WalletSessionPhase.ready;
    _clearLastError();
    if (notify) {
      notifyListeners();
    }
  }

  Future<void> setReadOnlyWalletIdentity(
    String address, {
    bool persist = true,
    bool loadData = true,
    bool syncBackend = false,
    int? expectedAuthEpoch,
    AccountCacheScope? accountScope,
    bool Function()? sessionStillValid,
    String? expectedAccountKey,
  }) async {
    if (_reportWalletUnavailable()) return;
    final sanitized = address.trim();
    if (sanitized.isEmpty) return;
    bool sessionCurrent() =>
        sessionStillValid?.call() ??
        (accountScope?.isCurrent ??
            !_isStaleAuthEpoch(
              expectedAuthEpoch,
              forWallet: sanitized,
              expectedAccountKey: expectedAccountKey,
            ));
    // Nothing of a session that ended is applied: the signer, the identity and
    // the persisted keys below all belong to the session the caller started in.
    if (!sessionCurrent()) return;
    final accountBoundRecovery =
        accountScope != null || sessionStillValid != null;
    final rollbackSnapshot = accountBoundRecovery || expectedAuthEpoch != null
        ? await _captureWalletImportSnapshot(
            _solanaWalletService!,
            withPhrase: false,
          )
        : null;
    Future<bool> rollbackIfEnded() async {
      if (sessionCurrent()) return false;
      if (rollbackSnapshot != null) {
        await _rollbackWalletImportIfCurrent(
          rollbackSnapshot,
          _solanaWalletService!,
          sanitized,
        );
      }
      return true;
    }

    if (await rollbackIfEnded()) return;

    final activeSignerAddress =
        (_solanaWalletService!.activePublicKey ?? '').trim();
    if (activeSignerAddress.isNotEmpty &&
        !WalletUtils.equals(activeSignerAddress, sanitized)) {
      _solanaWalletService.clearActiveKeyPair();
      _cachedDerivedCandidate = null;
    }
    if ((_externalSignerAddress ?? '').trim().isNotEmpty &&
        !WalletUtils.equals(_externalSignerAddress, sanitized)) {
      await clearExternalSigner(notify: false);
      if (await rollbackIfEnded()) return;
    }
    if (!WalletUtils.equals(_currentWalletAddress, sanitized)) {
      _clearEncryptedWalletBackupState();
      _mnemonicBackupRequiredForAuthority = false;
    }

    _lastError = null;
    _sessionPhase = WalletSessionPhase.restoring;
    _currentWalletAddress = sanitized;

    if (persist) {
      try {
        await _persistWalletIdentity(
          sanitized,
          expectedAuthEpoch: accountScope == null && sessionStillValid == null
              ? expectedAuthEpoch
              : null,
          sessionStillValid: accountScope != null || sessionStillValid != null
              ? sessionCurrent
              : null,
          expectedAccountKey: expectedAccountKey,
        );
      } catch (e) {
        _walletLog('setReadOnlyWalletIdentity: persist failed: $e');
      }
    }
    if (await rollbackIfEnded()) return;
    _setPreferredWalletForIdentity(
      sanitized,
      expectedAuthEpoch: accountScope == null && sessionStillValid == null
          ? expectedAuthEpoch
          : null,
      sessionStillValid: accountScope != null || sessionStillValid != null
          ? sessionCurrent
          : null,
      expectedAccountKey: expectedAccountKey,
    );

    if (await rollbackIfEnded()) return;

    try {
      await isMnemonicBackupRequired(walletAddress: sanitized);
    } catch (_) {}
    if (await rollbackIfEnded()) return;
    unawaited(
      refreshEncryptedWalletBackupStatus(
        walletAddress: sanitized,
        notify: true,
      ).catchError((Object error, StackTrace stackTrace) {
        _walletLog(
          'setReadOnlyWalletIdentity: encrypted backup status refresh failed: $error',
        );
        return null;
      }),
    );

    if (loadData) {
      await _loadData(
        authEpoch: accountBoundRecovery ? null : expectedAuthEpoch,
      );
    }
    if (await rollbackIfEnded()) return;
    if (syncBackend) {
      await _syncBackendData(
        sanitized,
        expectedAuthEpoch: accountBoundRecovery ? null : expectedAuthEpoch,
      );
    }
    if (await rollbackIfEnded()) return;
    _clearLastError();
    _sessionWalletAuthorityBlocked = false;
    notifyListeners();
  }

  Future<ExternalWalletConnectionResult?> connectExternalWallet(
    BuildContext context, {
    bool allowReplacingWalletIdentity = false,
    String? browserWalletId,
    bool preferBrowserWallet = true,
    bool syncBackend = true,
    VoidCallback? onApproved,
  }) async {
    if (_reportWalletUnavailable()) return null;
    final signer = ExternalWalletSignerService.instance;
    final result = await signer.connect(
      context,
      browserWalletId: browserWalletId,
      preferBrowserWallet: preferBrowserWallet,
    );
    // The wallet said yes; what follows can start a session.
    onApproved?.call();
    try {
      await bindExternalSigner(
        address: result.address,
        walletName: result.walletName,
        connectionResult: result,
        allowReplacingWalletIdentity: allowReplacingWalletIdentity,
        syncBackend: syncBackend,
      );
      return result;
    } catch (_) {
      if (signer.isConnectionCurrent(result)) {
        await signer.disconnect();
      }
      rethrow;
    }
  }

  Future<ExternalWalletConnectPlan> prepareExternalWalletConnectionPlan(
    BuildContext context,
  ) {
    if (_reportWalletUnavailable()) {
      return Future<ExternalWalletConnectPlan>.value(
        const ExternalWalletConnectPlan(
          route: ExternalWalletConnectRoute.unavailable,
          browserWallets: <BrowserSolanaWalletDefinition>[],
          reownAvailable: false,
        ),
      );
    }
    return ExternalWalletSignerService.instance.prepareConnectionPlan(context);
  }

  Future<void> bindExternalSigner({
    required String address,
    String? walletName,
    ExternalWalletConnectionResult? connectionResult,
    bool allowReplacingWalletIdentity = false,
    bool syncBackend = true,
  }) async {
    if (_reportWalletUnavailable()) return;
    final sanitized = address.trim();
    if (sanitized.isEmpty) {
      throw ArgumentError('External wallet address cannot be empty');
    }
    final externalSigner = ExternalWalletSignerService.instance;
    _requireLiveExternalSigner(
      externalSigner,
      sanitized,
      connectionResult: connectionResult,
    );
    final current = (_currentWalletAddress ?? '').trim();
    if (current.isNotEmpty &&
        !WalletUtils.equals(current, sanitized) &&
        !allowReplacingWalletIdentity) {
      throw StateError('External wallet must match the account wallet.');
    }
    if (current.isEmpty ||
        (allowReplacingWalletIdentity &&
            !WalletUtils.equals(current, sanitized))) {
      await setReadOnlyWalletIdentity(
        sanitized,
        loadData: true,
        syncBackend: syncBackend,
      );
    }

    _storeExternalSignerBinding(
      signer: externalSigner,
      address: sanitized,
      walletName: walletName,
      connectionResult: connectionResult,
    );
    _setPreferredWalletForIdentity(sanitized);
    notifyListeners();
  }

  void _requireLiveExternalSigner(
      ExternalWalletSignerService signer, String address,
      {ExternalWalletConnectionResult? connectionResult}) {
    final resultMatches = connectionResult == null ||
        (WalletUtils.equals(connectionResult.address, address) &&
            signer.isConnectionCurrent(connectionResult));
    if (!resultMatches ||
        !signer.isConnected ||
        !WalletUtils.equals(signer.connectedAddress, address)) {
      throw StateError('External wallet signer is not connected.');
    }
  }

  /// The only path that installs a connected external signer binding.
  /// Identity work may await, so the exact connection is checked again here.
  void _storeExternalSignerBinding({
    required ExternalWalletSignerService signer,
    required String address,
    required String? walletName,
    ExternalWalletConnectionResult? connectionResult,
  }) {
    _requireLiveExternalSigner(
      signer,
      address,
      connectionResult: connectionResult,
    );
    _externalSignerAddress = address;
    _sessionWalletAuthorityBlocked = false;
    final label = (walletName ?? '').trim();
    _externalSignerName = label.isEmpty ? 'External wallet' : label;
    _listenForExternalSignerInvalidation();
  }

  Future<void> clearExternalSigner({bool notify = true}) async {
    if (_reportWalletUnavailable()) return;
    _externalSignerAddress = null;
    _externalSignerName = null;
    _stopListeningForExternalSignerInvalidation();
    if (notify) notifyListeners();
  }

  void _listenForExternalSignerInvalidation() {
    if (_externalSignerInvalidationListener != null) return;
    final listener = _handleExternalSignerInvalidation;
    _externalSignerInvalidationListener = listener;
    ExternalWalletSignerService.instance.addListener(listener);
  }

  @visibleForTesting
  bool get hasExternalSignerInvalidationListenerForTesting =>
      _externalSignerInvalidationListener != null;

  void _stopListeningForExternalSignerInvalidation() {
    final listener = _externalSignerInvalidationListener;
    if (listener == null) return;
    ExternalWalletSignerService.instance.removeListener(listener);
    _externalSignerInvalidationListener = null;
  }

  void _handleExternalSignerInvalidation() {
    final boundAddress = (_externalSignerAddress ?? '').trim();
    if (boundAddress.isEmpty) return;
    final signer = ExternalWalletSignerService.instance;
    if (signer.isConnected &&
        WalletUtils.equals(signer.connectedAddress, boundAddress)) {
      return;
    }

    _externalSignerAddress = null;
    _externalSignerName = null;
    _stopListeningForExternalSignerInvalidation();
    notifyListeners();
  }

  Future<bool> dispatchExternalWalletReturn(Uri uri) async {
    if (_reportWalletUnavailable()) return false;
    final handled = await ExternalWalletSignerService.instance.dispatchEnvelope(
      uri,
    );
    if (handled) {
      final address = ExternalWalletSignerService.instance.connectedAddress;
      if ((address ?? '').trim().isNotEmpty) {
        await bindExternalSigner(
          address: address!,
          walletName: ExternalWalletSignerService.instance.connectedWalletName,
        );
      }
    }
    return handled;
  }

  /// Loads balances, tokens and history when a wallet-dependent screen opens.
  ///
  /// Startup restores the wallet identity without this network sync, so a
  /// screen that shows wallet values asks for it here. A load of the same
  /// wallet on the same network within [maxAge] is reused, and a load already
  /// in flight is joined rather than repeated.
  Future<void> ensureWalletData({
    Duration maxAge = const Duration(minutes: 2),
  }) {
    if (_reportWalletUnavailable()) return Future<void>.value();
    final key = _walletDataKey;
    if (key == null) return Future<void>.value();
    final loadedAt = _walletDataLoadedAt;
    if (_walletDataLoadedKey == key &&
        loadedAt != null &&
        DateTime.now().difference(loadedAt) < maxAge) {
      return Future<void>.value();
    }
    return _loadData();
  }

  String? get _walletDataKey {
    if (!walletOperationsAvailable) return null;
    final address = (_currentWalletAddress ?? '').trim();
    if (address.isEmpty) return null;
    return '${_solanaWalletService!.currentNetwork}|$address';
  }

  int _loadSequence = 0;
  Future<void>? _walletDataLoad;
  String? _walletDataLoadKey;
  String? _walletDataLoadedKey;
  DateTime? _walletDataLoadedAt;

  /// The wallet and network whose latest read failed.
  String? _walletDataUnreadKey;
  bool _walletBalanceReadFailed = false;
  bool _walletTokenListReadFailed = false;
  bool _walletTransactionHistoryReadFailed = false;

  /// [authEpoch] is the auth session the load serves; absent, it is the session
  /// current when the load begins. The balance fetches take seconds, and the
  /// backend sync that follows them must not log this wallet in over a session
  /// that moved on meanwhile.
  Future<void> _loadData(
      {int? authEpoch, bool fresh = false, bool syncBackend = true}) {
    if (!walletOperationsAvailable) {
      _reportWalletUnavailable();
      return Future<void>.value();
    }
    // Ordinary reads coalesce. A post-submission read supersedes them.
    final key = _walletDataKey ?? '';
    final inFlight = _walletDataLoad;
    if (!fresh && inFlight != null && _walletDataLoadKey == key) {
      return inFlight;
    }
    final load = _loadDataUncoalesced(
      key,
      syncBackend ? authEpoch ?? _apiService.authSessionEpoch : null,
      ++_loadSequence,
    );
    _walletDataLoad = load;
    _walletDataLoadKey = key;
    load.whenComplete(() {
      if (identical(_walletDataLoad, load)) {
        _walletDataLoad = null;
        _walletDataLoadKey = null;
      }
    }).ignore();
    return load;
  }

  Future<void> _loadDataUncoalesced(
      String key, int? authEpoch, int sequence) async {
    bool current() =>
        sequence == _loadSequence && (_walletDataKey ?? '') == key;
    _isLoading = true;
    _sessionPhase = WalletSessionPhase.restoring;
    notifyListeners();

    _walletLog('_loadData: starting');

    try {
      _walletLog('_loadData: loading from blockchain');
      final historyError = await _loadFromBlockchain(authEpoch, sequence);
      if (!current()) return;
      _walletDataUnreadKey = historyError == null ? null : key;
      if (historyError != null) {
        _setLastError(historyError);
      } else if (_wallet != null) {
        _clearLastError();
      }
      if (key.isNotEmpty && _wallet != null) {
        _walletDataLoadedKey = key;
        // Balances without their history are asked for again next time.
        _walletDataLoadedAt = historyError == null ? DateTime.now() : null;
      }
    } catch (e) {
      if (current()) {
        _walletDataUnreadKey = key;
        _walletDataLoadedAt = null;
        _setLastError(e);
      }
    } finally {
      if (sequence == _loadSequence) {
        _isLoading = false;
        if (current() && _sessionPhase == WalletSessionPhase.restoring) {
          _sessionPhase = WalletSessionPhase.ready;
        }
        notifyListeners();
      }
    }
  }

  /// Throws when the balances cannot be read. Returns the error of a history
  /// that could not be read beside balances that could.
  Future<Object?> _loadFromBlockchain(int? loadEpoch, int sequence) async {
    final requestedKey = _walletDataKey;
    try {
      if (_currentWalletAddress == null) {
        _walletLog('no wallet address available; clearing wallet data');
        // Clear all data when mock is disabled and no real wallet
        _wallet = null;
        _tokens = [];
        _transactions = [];
        return null;
      }

      // Load Solana wallet data
      return await _loadSolanaWallet(
          _currentWalletAddress!, loadEpoch, sequence);
    } catch (e) {
      if (sequence != _loadSequence || _walletDataKey != requestedKey) {
        return null;
      }
      _walletLog('error loading blockchain data: $e');
      // Figures read earlier for this same wallet stay; no others may.
      if (_walletDataLoadedKey != requestedKey) {
        _wallet = null;
        _tokens = [];
        // A payment just sent from here is still shown.
        _transactions = _mergeTransactions(const <WalletTransaction>[]);
      }
      rethrow;
    }
  }

  Future<Object?> _loadSolanaWallet(
      String address, int? authEpoch, int sequence) async {
    final requestedKey = _walletDataKey;
    _walletBalanceReadFailed = false;
    _walletTokenListReadFailed = false;
    _walletTransactionHistoryReadFailed = false;
    try {
      late final double solBalance;
      try {
        solBalance = await _solanaWalletService!.getBalance(address);
      } catch (_) {
        if (sequence == _loadSequence && _walletDataKey == requestedKey) {
          _walletBalanceReadFailed = true;
        }
        rethrow;
      }
      late final List<TokenBalance> tokenBalances;
      try {
        tokenBalances = await _solanaWalletService.getTokenBalances(address);
      } catch (_) {
        if (sequence == _loadSequence && _walletDataKey == requestedKey) {
          _walletTokenListReadFailed = true;
        }
        rethrow;
      }
      Object? historyError;
      List<WalletTransaction>? transactionHistory;
      try {
        transactionHistory = await _solanaWalletService.getTransactionHistory(
          address,
          limit: 50,
        );
      } catch (e) {
        historyError = e;
        if (sequence == _loadSequence && _walletDataKey == requestedKey) {
          _walletTransactionHistoryReadFailed = true;
        }
      }
      if (sequence != _loadSequence || _walletDataKey != requestedKey) {
        return null;
      }

      // Native SOL token first
      _tokens = [
        Token(
          id: 'sol_native',
          name: 'Solana',
          symbol: 'SOL',
          type: TokenType.native,
          balance: solBalance,
          // No trustworthy price source is wired up, so no monetary value is claimed.
          // Reporting an invented figure as a real valuation would be worse than reporting none.
          value: 0.0,
          changePercentage: 0.0,
          contractAddress: 'native',
          decimals: 9,
          logoUrl: ApiKeys.solanaNativeTokenLogoUrl,
          network: 'Solana',
        ),
      ];

      // Add SPL tokens
      final kub8Mint = WalletUtils.canonical(ApiKeys.kub8MintAddress);
      for (final t in tokenBalances) {
        final isKub8 = WalletUtils.equals(t.mint, kub8Mint);
        _tokens.add(Token(
          id: 'spl_${t.mint}',
          name: t.name,
          symbol: t.symbol,
          type: isKub8 ? TokenType.governance : TokenType.erc20,
          balance: t.balance,
          // See above: token balances are real, fiat valuations are not available.
          value: 0.0,
          changePercentage: 0.0,
          contractAddress: t.mint,
          decimals: t.decimals,
          logoUrl: t.logoUrl,
          network: 'Solana',
          preferredSourceTokenAccount: t.preferredSourceTokenAccount,
          ownedTokenAccounts: t.ownedTokenAccounts,
        ));
      }

      _transactions = _mergeTransactions(transactionHistory ??
          (_walletDataLoadedKey == requestedKey
              ? _transactions
              : const <WalletTransaction>[]));

      _wallet = Wallet(
        id: 'wallet_${address.substring(0, 8)}',
        address: address,
        name: 'Solana Wallet',
        network: 'Solana',
        tokens: _tokens,
        transactions: _visibleTransactions(_transactions),
        totalValue: _tokens.fold(0.0, (sum, token) => sum + token.value),
        lastUpdated: DateTime.now(),
      );

      if (authEpoch != null) {
        await _syncBackendData(address,
            expectedAuthEpoch: authEpoch, allowSignIn: false);
      }
      return historyError;
    } catch (e) {
      _walletLog('error loading Solana wallet: $e');
      rethrow;
    }
  }

  List<WalletTransaction> _visibleTransactions(
    List<WalletTransaction> transactions,
  ) {
    return transactions
        .where((transaction) => !transaction.isLinkedSecondaryAction)
        .toList();
  }

  List<WalletTransaction> _mergeTransactions(
    List<WalletTransaction> chainTransactions,
  ) {
    final merged = <String, WalletTransaction>{};

    for (final transaction in _transactionOverridesBySignature.values) {
      if (transaction.fromAddress != _currentWalletAddress) continue;
      if (transaction.signature.trim().isEmpty) continue;
      merged[transaction.signature] = transaction;
    }

    for (final chainTransaction in chainTransactions) {
      final signature = chainTransaction.signature.trim();
      if (signature.isEmpty) continue;
      final existing = merged[signature];
      merged[signature] = existing == null
          ? chainTransaction
          : _mergeTransactionPair(existing, chainTransaction);
    }

    final result = merged.values.toList()
      ..sort((a, b) {
        final slotCompare = (b.slot ?? 0).compareTo(a.slot ?? 0);
        if (slotCompare != 0) {
          return slotCompare;
        }
        return b.timestamp.compareTo(a.timestamp);
      });
    return result;
  }

  WalletTransaction _mergeTransactionPair(
    WalletTransaction current,
    WalletTransaction incoming,
  ) {
    final chainPreferred =
        _transactionRichness(incoming) > _transactionRichness(current);
    final preferred = chainPreferred ? incoming : current;
    final fallback = chainPreferred ? current : incoming;
    final mergedStatus = _moreAdvancedStatus(current.status, incoming.status);
    final mergedFinality =
        _moreAdvancedFinality(current.finality, incoming.finality);
    final mergedFeeAmount = preferred.feeAmount ?? fallback.feeAmount;
    final feeSource = preferred.feeAmount != null ? preferred : fallback;
    final mergedTimestamp = _pickMergedTimestamp(
      preferred: preferred,
      fallback: fallback,
    );
    final mergedConfirmationCount = _maxNullableInt(
      preferred.confirmationCount,
      fallback.confirmationCount,
    );
    final mergedIsOptimistic =
        (current.isOptimistic || incoming.isOptimistic) &&
            (mergedStatus == TransactionStatus.submitted ||
                mergedStatus == TransactionStatus.pending);

    return preferred.copyWith(
      status: mergedStatus,
      finality: mergedFinality,
      direction: preferred.direction != WalletTransactionDirection.neutral
          ? preferred.direction
          : fallback.direction,
      token: preferred.token.isNotEmpty ? preferred.token : fallback.token,
      tokenMint: preferred.tokenMint ?? fallback.tokenMint,
      assetKind: preferred.assetKind != WalletTransactionAssetKind.unknown
          ? preferred.assetKind
          : fallback.assetKind,
      amount: preferred.amount > 0 ? preferred.amount : fallback.amount,
      amountIn: preferred.amountIn ?? fallback.amountIn,
      amountOut: preferred.amountOut ?? fallback.amountOut,
      netAmount: preferred.netAmount ?? fallback.netAmount,
      primaryCounterparty:
          preferred.primaryCounterparty ?? fallback.primaryCounterparty,
      fromAddress: preferred.fromAddress ?? fallback.fromAddress,
      toAddress: preferred.toAddress ?? fallback.toAddress,
      timestamp: mergedTimestamp,
      slot: preferred.slot ?? fallback.slot,
      confirmationCount: mergedConfirmationCount,
      lastValidBlockHeight:
          preferred.lastValidBlockHeight ?? fallback.lastValidBlockHeight,
      isOptimistic: mergedIsOptimistic,
      feeAmount: mergedFeeAmount,
      feeToken: feeSource.feeToken.isNotEmpty
          ? feeSource.feeToken
          : (preferred.feeToken.isNotEmpty
              ? preferred.feeToken
              : fallback.feeToken),
      feeTokenMint: feeSource.feeTokenMint ??
          preferred.feeTokenMint ??
          fallback.feeTokenMint,
      gasUsed: preferred.gasUsed ?? fallback.gasUsed,
      gasFee: preferred.gasFee ?? fallback.gasFee,
      swapToToken: preferred.swapToToken ?? fallback.swapToToken,
      swapToAmount: preferred.swapToAmount ?? fallback.swapToAmount,
      explorerUrl: preferred.explorerUrl ?? fallback.explorerUrl,
      assetChanges: preferred.assetChanges.isNotEmpty
          ? preferred.assetChanges
          : fallback.assetChanges,
      relatedTransactions: _mergeRelatedTransactions(
        current.relatedTransactions,
        incoming.relatedTransactions,
      ),
      metadata: {
        ...fallback.metadata,
        ...preferred.metadata,
      },
    );
  }

  DateTime _pickMergedTimestamp({
    required WalletTransaction preferred,
    required WalletTransaction fallback,
  }) {
    final preferredHasChainSlot = preferred.slot != null;
    final fallbackHasChainSlot = fallback.slot != null;

    if (preferredHasChainSlot && !fallbackHasChainSlot) {
      return preferred.timestamp;
    }
    if (!preferredHasChainSlot && fallbackHasChainSlot) {
      return fallback.timestamp;
    }
    return preferred.timestamp.isBefore(fallback.timestamp)
        ? preferred.timestamp
        : fallback.timestamp;
  }

  int? _maxNullableInt(int? first, int? second) {
    if (first == null) return second;
    if (second == null) return first;
    return max(first, second);
  }

  List<WalletRelatedTransaction> _mergeRelatedTransactions(
    List<WalletRelatedTransaction> first,
    List<WalletRelatedTransaction> second,
  ) {
    final merged = <String, WalletRelatedTransaction>{};
    for (final item in [...first, ...second]) {
      final signature = item.signature.trim();
      if (signature.isEmpty) continue;
      final existing = merged[signature];
      if (existing == null) {
        merged[signature] = item;
        continue;
      }
      merged[signature] = item.copyWith(
        label: item.label.isNotEmpty ? item.label : existing.label,
        token: item.token ?? existing.token,
        tokenMint: item.tokenMint ?? existing.tokenMint,
        amount: item.amount ?? existing.amount,
        status: _moreAdvancedStatus(existing.status, item.status),
        explorerUrl: item.explorerUrl ?? existing.explorerUrl,
        metadata: {
          ...existing.metadata,
          ...item.metadata,
        },
      );
    }
    return merged.values.toList();
  }

  int _transactionRichness(WalletTransaction transaction) {
    var score = 0;
    if (transaction.assetChanges.isNotEmpty) score += 4;
    if (transaction.amount > 0) score += 2;
    if (transaction.fromAddress != null || transaction.toAddress != null) {
      score += 2;
    }
    if (transaction.primaryCounterparty != null) score += 1;
    if (transaction.relatedTransactions.isNotEmpty) score += 1;
    if (transaction.confirmationCount != null) score += 1;
    if (transaction.swapToToken != null) score += 1;
    return score;
  }

  TransactionStatus _moreAdvancedStatus(
    TransactionStatus first,
    TransactionStatus second,
  ) {
    final firstRank = _transactionStatusRank(first);
    final secondRank = _transactionStatusRank(second);
    return firstRank >= secondRank ? first : second;
  }

  int _transactionStatusRank(TransactionStatus status) {
    switch (status) {
      case TransactionStatus.submitted:
        return 0;
      case TransactionStatus.pending:
        return 1;
      case TransactionStatus.confirmed:
        return 2;
      case TransactionStatus.finalized:
        return 3;
      case TransactionStatus.failed:
        return 4;
    }
  }

  WalletTransactionFinality _moreAdvancedFinality(
    WalletTransactionFinality first,
    WalletTransactionFinality second,
  ) {
    final firstRank = _finalityRank(first);
    final secondRank = _finalityRank(second);
    return firstRank >= secondRank ? first : second;
  }

  int _finalityRank(WalletTransactionFinality finality) {
    switch (finality) {
      case WalletTransactionFinality.unknown:
        return 0;
      case WalletTransactionFinality.processed:
        return 1;
      case WalletTransactionFinality.confirmed:
        return 2;
      case WalletTransactionFinality.finalized:
        return 3;
    }
  }

  void _rememberTransactionOverride(WalletTransaction transaction) {
    final signature = transaction.signature.trim();
    if (signature.isEmpty) return;
    final existing = _transactionOverridesBySignature[signature];
    _transactionOverridesBySignature[signature] = existing == null
        ? transaction
        : _mergeTransactionPair(existing, transaction);
  }

  /// Syncs the wallet's backend profile and, when this provider owns signer
  /// authority, its wallet-signed session.
  ///
  /// [expectedAuthEpoch] is the auth session the caller started under. When
  /// absent, the session is the one current when the sync begins: the signature
  /// follows several network awaits, and a session that moved on meanwhile
  /// (another account, or a logout) must receive neither this wallet's profile
  /// nor its token.
  Future<bool> _syncBackendData(
    String address, {
    int? expectedAuthEpoch,
    bool allowSignIn = true,
  }) async {
    final sessionEpoch = expectedAuthEpoch ?? _apiService.authSessionEpoch;
    // The account the session belongs to at entry. With the epoch, it binds the
    // sync: a changed epoch ends it unless the live session is still this
    // account's (link, refresh, a non-wallet sign-in token swap).
    final entryAccountKey = _apiService.pendingAuthAccountKey;
    bool sessionEnded() {
      if (!_isStaleAuthEpoch(sessionEpoch, forWallet: address)) return false;
      return entryAccountKey.isEmpty ||
          _apiService.pendingAuthAccountKey != entryAccountKey;
    }

    // Safety net: account-link wallet setup must never reach backend
    // register/login. The local-only account-link methods are not supposed to
    // call this at all, but guard here in case any wallet create/import/connect
    // path is reused while account-link suppression is active.
    if (_suppressAccountLinkIdentityPersistence) {
      _walletLog('_syncBackendData skipped during account-link wallet setup');
      return true;
    }
    // A sync that starts after its session ended is never bound to the account
    // that replaced it.
    if (_isStaleAuthEpoch(sessionEpoch, forWallet: address)) return false;
    try {
      // Profile bootstrap only: warm the user cache and register a wallet that
      // has no profile yet. The account's profile itself is held by the
      // profile provider, not copied here.
      try {
        // Request fresh profile when syncing backend data for connected wallet
        final user = await UserService.getUserById(address, forceRefresh: true);
        if (sessionEnded()) return false;
        if (user == null) {
          try {
            await _apiService.getProfileByWallet(address);
            if (sessionEnded()) return false;
          } catch (e) {
            if (sessionEnded()) return false;
            if (allowSignIn && e.toString().contains('Profile not found')) {
              try {
                final reg = await _apiService.session.registerWalletBootstrap(
                  walletAddress: address,
                  username: 'user_${address.substring(0, 6)}',
                );
                _walletLog('_syncBackendData: registerWallet response: $reg');
                if (sessionEnded()) return false;
                try {
                  await _apiService.getProfileByWallet(address);
                  if (sessionEnded()) return false;
                } catch (_) {
                  await UserService.getUserById(address, forceRefresh: true);
                  if (sessionEnded()) return false;
                }
              } catch (regErr) {
                _walletLog('_syncBackendData: registerWallet failed: $regErr');
              }
            } else {
              rethrow;
            }
          }
        }
      } catch (e) {
        _walletLog('_syncBackendData: profile lookup failed: $e');
      }

      // Canonical user snapshot (achievement token total)
      try {
        final snapshot = await StatsApiService(api: _apiService).fetchSnapshot(
          entityType: 'user',
          entityId: address,
          metrics: const ['achievementTokensTotal'],
          scope: 'public',
        );
        if (sessionEnded()) return false;
        _achievementTokenTotal =
            (snapshot.counters['achievementTokensTotal'] ?? 0).toDouble();
      } catch (e) {
        _walletLog('stats snapshot fetch failed: $e');
      }

      // Balance and activity reads never own a login, even after creation.
      if (!allowSignIn) return !sessionEnded();

      // Keep backend auth aligned only when this provider owns signer
      // authority. Profile bootstrap above is separate from session issuance.
      try {
        if (sessionEnded()) return false;
        if (await ensureBackendSessionForActiveSigner(
          walletAddress: address,
          // Rebound to the live epoch of the same account: nothing awaits
          // between the check above and the ensure's own entry check.
          expectedAuthEpoch: _apiService.authSessionEpoch,
        )) {
          _walletLog('_syncBackendData: signer-backed session ensured');
        } else if (sessionEnded()) {
          return false;
        } else if (AppConfig.enableDebugIssueToken) {
          // Bound to the session current here: the call awaits the network.
          final debugEpoch = _apiService.authSessionEpoch;
          final issued = await _apiService.issueDebugTokenForWallet(address);
          _walletLog('_syncBackendData: debug token issued=$issued');
          if (issued && debugEpoch == _apiService.authSessionEpoch) {
            await _apiService.loadAuthToken();
          }
        }
      } catch (e) {
        _walletLog('_syncBackendData: session ensure failed: $e');
      }

      notifyListeners();
    } catch (e) {
      _walletLog('backend sync error: $e');
      _setLastError(e);
    }
    return true;
  }

  // Balance visibility toggle
  void toggleBalanceVisibility() {
    _isBalanceVisible = !_isBalanceVisible;
    notifyListeners();
  }

  // Token methods
  Token? getTokenBySymbol(String symbol) {
    try {
      return tokens.firstWhere((token) => token.symbol == symbol);
    } catch (e) {
      return null;
    }
  }

  Token? getTokenByMint(String? mint) {
    if (mint == null) return null;
    final normalized = mint.trim();
    if (normalized.isEmpty) return null;

    // Reads the public holdings view rather than the backing field, so every consumer sees the
    // same token set.
    for (final token in tokens) {
      if (token.contractAddress == normalized) {
        return token;
      }
    }

    if (normalized == ApiKeys.wrappedSolMintAddress) {
      return transactionToken('native');
    }
    return null;
  }

  /// The wallet's canonical KUB8 holding, identified by mint.
  ///
  /// A token that merely calls itself "KUB8" is not KUB8: symbols are display metadata and can
  /// be set to anything by whoever created the mint.
  Token? kub8TokenForMint(String mintAddress) => getTokenByMint(mintAddress);

  /// Raw base-unit balance of the canonical KUB8 mint currently held by this wallet.
  ///
  /// This is a UX signal only. The backend verifies the actual on-chain transfer before any
  /// promotion is treated as paid.
  BigInt kub8RawBalanceForMint(String mintAddress, int decimals) {
    final token = getTokenByMint(mintAddress);
    if (token == null) return BigInt.zero;
    try {
      return TokenAmounts.fromDouble(token.balance, decimals);
    } on TokenAmountException {
      return BigInt.zero;
    }
  }

  List<Token> getTokensByType(TokenType type) {
    return _tokens.where((token) => token.type == type).toList();
  }

  double getTokenBalance(String symbol) {
    final token = getTokenBySymbol(symbol);
    return token?.balance ?? 0.0;
  }

  Future<int> solTransferNetworkFee() => _solanaWalletService!
      .solTransferNetworkFee(_currentWalletAddress!)
      .timeout(const Duration(seconds: 10));

  Map<String, String> _requireSources(
      List<TokenAccountHolding> accounts, Map<String, BigInt> legs) {
    if (accounts.isEmpty) throw const MissingWalletToken();
    final sources = transferSources(accounts, legs);
    if (sources == null) {
      if (spendableUnits(accounts) >= legs.values.reduce((a, b) => a + b)) {
        throw const SplitTokenBalance();
      }
      throw const SolanaWalletSendException(
          'Insufficient balance including fees.');
    }
    return sources;
  }

  BackendWalletFeeSplitterConfigDto _buildDirectFeeSplitterFallbackConfig() {
    final teamFeePct = ApiKeys.kubusTeamFeePct;
    final treasuryFeePct = ApiKeys.kubusTreasuryFeePct;
    final totalFeePct = teamFeePct + treasuryFeePct;
    final platformFeeBps =
        (totalFeePct * 10000).round().clamp(0, 10000).toInt();
    final teamShareBpsOfPlatformFee = platformFeeBps > 0
        ? ((teamFeePct / totalFeePct) * 10000).round().clamp(0, 10000).toInt()
        : 0;
    return BackendWalletFeeSplitterConfigDto(
      enabled: true,
      mode: 'direct',
      effectiveMode: 'direct',
      feeVaultOwnerAddress: ApiKeys.kubusSwapFeeVaultOwner,
      teamWalletAddress: ApiKeys.kubusTeamWallet,
      treasuryWalletAddress: ApiKeys.kubusTreasuryWallet,
      teamFeePct: teamFeePct,
      treasuryFeePct: treasuryFeePct,
      totalFeePct: totalFeePct,
      platformFeeBps: platformFeeBps,
      teamShareBpsOfPlatformFee: teamShareBpsOfPlatformFee,
      treasuryShareBpsOfPlatformFee:
          platformFeeBps > 0 ? 10000 - teamShareBpsOfPlatformFee : 0,
      requiresBackendSettlementRequest: false,
      backendFallbackReady: false,
      programReady: false,
      disabledReason: null,
      requestedMode: null,
      requestPath: null,
      solanaRpcUrl: null,
      program: null,
    );
  }

  BackendWalletFeeSplitterConfigDto _buildDisabledFeeSplitterFallbackConfig({
    required String reason,
  }) {
    return BackendWalletFeeSplitterConfigDto(
      enabled: false,
      mode: 'disabled',
      effectiveMode: 'disabled',
      feeVaultOwnerAddress: ApiKeys.kubusSwapFeeVaultOwner,
      teamWalletAddress: ApiKeys.kubusTeamWallet,
      treasuryWalletAddress: ApiKeys.kubusTreasuryWallet,
      teamFeePct: ApiKeys.kubusTeamFeePct,
      treasuryFeePct: ApiKeys.kubusTreasuryFeePct,
      totalFeePct: 0,
      platformFeeBps: 0,
      teamShareBpsOfPlatformFee: 0,
      treasuryShareBpsOfPlatformFee: 0,
      requiresBackendSettlementRequest: false,
      backendFallbackReady: false,
      programReady: false,
      disabledReason: reason,
      requestedMode: null,
      requestPath: null,
      solanaRpcUrl: null,
      program: null,
    );
  }

  Future<BackendWalletFeeSplitterConfigDto> _getWalletFeeSplitterConfig({
    bool forceRefresh = false,
  }) async {
    if (!AppConfig.isFeatureEnabled('walletSettlements')) {
      return _buildDisabledFeeSplitterFallbackConfig(
        reason: 'Wallet settlements feature is disabled in app config.',
      );
    }
    final now = DateTime.now();
    if (!forceRefresh &&
        _walletFeeSplitterConfigCache != null &&
        _walletFeeSplitterConfigFetchedAt != null &&
        now.difference(_walletFeeSplitterConfigFetchedAt!) <=
            _walletFeeSplitterConfigCacheTtl) {
      return _walletFeeSplitterConfigCache!;
    }

    try {
      final config = await _apiService.walletSettlements.getFeeSplitterConfig();
      final hasRequiredWallets = config.teamWalletAddress.trim().isNotEmpty &&
          config.treasuryWalletAddress.trim().isNotEmpty;
      final resolvedConfig = (!config.enabled ||
              config.feeVaultOwnerAddress.trim().isEmpty ||
              !hasRequiredWallets)
          // Direct mode is an explicit emergency kill-switch only.
          // Default behavior is disabled settlement rather than silent direct fallback.
          ? (ApiKeys.allowDirectWalletSettlementFallback
              ? _buildDirectFeeSplitterFallbackConfig()
              : _buildDisabledFeeSplitterFallbackConfig(
                  reason: config.disabledReason ??
                      'Wallet settlement configuration is unavailable.',
                ))
          : config;
      _walletFeeSplitterConfigCache = resolvedConfig;
      _walletFeeSplitterConfigFetchedAt = now;
      return resolvedConfig;
    } catch (e) {
      _walletLog('wallet fee splitter config fetch failed: $e');
      final fallback = ApiKeys.allowDirectWalletSettlementFallback
          ? _buildDirectFeeSplitterFallbackConfig()
          : _buildDisabledFeeSplitterFallbackConfig(
              reason:
                  'Wallet settlement config endpoint is unavailable. Direct fallback is disabled.',
            );
      _walletFeeSplitterConfigCache = fallback;
      _walletFeeSplitterConfigFetchedAt = now;
      return fallback;
    }
  }

  Map<String, int> _splitPlatformFeeRawAmounts({
    required int totalPlatformFeeRaw,
    required int teamShareBpsOfPlatformFee,
  }) {
    if (totalPlatformFeeRaw <= 0) {
      return const <String, int>{
        'team': 0,
        'treasury': 0,
      };
    }
    final totalRaw = BigInt.from(totalPlatformFeeRaw);
    final teamRaw = (totalRaw * BigInt.from(teamShareBpsOfPlatformFee)) ~/
        BigInt.from(10000);
    final treasuryRaw = totalRaw - teamRaw;
    return <String, int>{
      'team': TokenAmounts.checkedInt(teamRaw),
      'treasury': TokenAmounts.checkedInt(treasuryRaw),
    };
  }

  double _rawTokenAmountToUi(int rawAmount, int decimals) {
    if (rawAmount <= 0) {
      return 0;
    }
    return rawAmount / pow(10, decimals);
  }

  Future<SubmittedSolanaTransactionRecord> _submitUnsignedTransactionRecord(
    UnsignedSolanaTransactionRecord unsignedTransaction, {
    Map<String, dynamic> metadata = const <String, dynamic>{},
  }) async {
    final signedTransaction = await signTransactionBase64(
      unsignedTransaction.transactionBase64,
    );
    final signature = await _solanaWalletService!.submitSignedTransactionBase64(
      signedTransaction,
      lastValidBlockHeight: unsignedTransaction.lastValidBlockHeight,
    );
    return SubmittedSolanaTransactionRecord(
      signature: signature,
      lastValidBlockHeight: unsignedTransaction.lastValidBlockHeight,
      explorerUrl: _solanaWalletService.buildExplorerTransactionUrl(signature),
      metadata: {
        ...unsignedTransaction.metadata,
        ...metadata,
      },
    );
  }

  // Transaction methods
  List<WalletTransaction> getRecentTransactions({int limit = 10}) {
    final transactions = List<WalletTransaction>.from(
      _visibleTransactions(_transactions),
    )..sort((a, b) {
        final slotCompare = (b.slot ?? 0).compareTo(a.slot ?? 0);
        if (slotCompare != 0) {
          return slotCompare;
        }
        return b.timestamp.compareTo(a.timestamp);
      });
    return transactions.take(limit).toList();
  }

  List<WalletTransaction> getTransactionsByType(TransactionType type) {
    return _visibleTransactions(_transactions)
        .where((tx) => tx.type == type)
        .toList();
  }

  List<WalletTransaction> getTransactionsByToken(String token) {
    return _visibleTransactions(_transactions)
        .where((tx) => tx.token == token)
        .toList();
  }

  /// Send an exact number of raw SPL base units to `toAddress`, with no fee overlay.
  ///
  /// Used for platform payments such as promotions, where the quoted amount IS the platform's
  /// revenue and adding a fee split on top would overcharge the user. The token is identified by
  /// mint; the decimals must match what the mint actually reports, which the underlying transfer
  /// re-checks against the RPC before signing.
  ///
  /// Returns the submitted signature. Both internally managed and external signers go through
  /// their existing abstractions, so no separate wallet implementation is introduced.
  Future<SubmittedSolanaTransactionRecord?> sendSplTokenPaymentRaw({
    required String mintAddress,
    required String toAddress,
    required BigInt rawAmount,
    required int decimals,
  }) async {
    if (_reportWalletUnavailable()) return null;
    if (!canTransact ||
        _currentWalletAddress == null ||
        _currentWalletAddress!.isEmpty) {
      throw Exception('Connect wallet before sending transactions');
    }
    if (toAddress.trim().isEmpty) {
      throw Exception('Recipient address is required');
    }
    TokenAmounts.checkedInt(rawAmount);
    if (rawAmount <= BigInt.zero) {
      throw Exception('Amount must be greater than zero');
    }

    final walletAddress = _currentWalletAddress!;
    final tokenMeta = getTokenByMint(mintAddress);
    if (tokenMeta == null) {
      throw SolanaWalletSendException(
        'This wallet holds no token account for the requested mint. Refresh your wallet and try again.',
      );
    }
    if (tokenMeta.decimals != decimals) {
      throw SolanaWalletSendException(
        'Token decimals mismatch for this mint. Expected $decimals but the wallet reports ${tokenMeta.decimals}.',
      );
    }

    final service = _solanaWalletService!;
    final account = AccountIdentity.accountKey;
    return service.guardPayment(
      sender: walletAddress,
      recipient: toAddress.trim(),
      mint: mintAddress,
      units: rawAmount,
      // A promotion keeps its own record of which request was paid.
      tellArrived: false,
      stillCurrent: () =>
          currentWalletAddress == walletAddress &&
          AccountIdentity.accountKey == account &&
          canTransact,
      submit: () async {
        final sourceAccounts = _requireSources(
            tokenMeta.ownedTokenAccounts, {'primary': rawAmount});

        final useExternalSigner = hasExternalSigner && !hasLocalSigner;
        return useExternalSigner
            ? await _submitUnsignedTransactionRecord(
                await service.buildTransferSplTokenTransactionBase64Raw(
                  fromAddress: walletAddress,
                  mint: mintAddress,
                  toAddress: toAddress,
                  rawAmount: rawAmount,
                  decimals: decimals,
                  sourceTokenAccount: sourceAccounts['primary'],
                ),
              )
            : await service.transferSplTokenRaw(
                mint: mintAddress,
                toAddress: toAddress,
                rawAmount: rawAmount,
                decimals: decimals,
                sourceTokenAccount: sourceAccounts['primary'],
              );
      },
    );
  }

  /// [token] is a case-sensitive SPL mint or 'native' for SOL.
  Future<WalletTransactionSubmissionResult?> sendTransaction({
    required String token,
    required double amount,
    required String toAddress,
    double? gasPrice,
    Map<String, dynamic>? metadata,
  }) async {
    if (_reportWalletUnavailable()) return null;
    if (!canTransact ||
        _currentWalletAddress == null ||
        _currentWalletAddress!.isEmpty) {
      throw Exception('Connect wallet before sending transactions');
    }
    if (toAddress.trim().isEmpty) {
      throw Exception('Recipient address is required');
    }
    if (!amount.isFinite || amount <= 0) {
      throw Exception('Amount must be greater than zero');
    }

    try {
      final walletAddress = _currentWalletAddress!;
      final tokenMeta = transactionToken(token);
      if (tokenMeta == null) throw const MissingWalletToken();
      final isSol = tokenMeta.isSol;
      final mint = tokenMeta.contractAddress;
      final decimals = tokenMeta.decimals;
      final units = TokenAmounts.fromDouble(amount, decimals);
      TokenAmounts.checkedInt(units);
      if (units <= BigInt.zero) throw ArgumentError('Invalid token amount');
      final legs = tokenMeta.transferLegs(units);
      if (legs.values.reduce((a, b) => a + b) > tokenMeta.balanceUnits) {
        throw Exception('Insufficient balance including fees.');
      }
      final feeTeam = TokenAmounts.toDisplayDouble(
          legs['team_fee'] ?? BigInt.zero, decimals);
      final feeTreasury = TokenAmounts.toDisplayDouble(
          legs['treasury_fee'] ?? BigInt.zero, decimals);
      final service = _solanaWalletService!;
      final network = currentSolanaNetwork;
      final useExternalSigner = hasExternalSigner && !hasLocalSigner;
      final submittedAt = DateTime.now();
      final partialErrors = <String>[];
      var feeUnknown = false;
      late final Map<String, String> splSourceAccounts;
      final account = AccountIdentity.accountKey;
      bool samePayer() =>
          currentWalletAddress == walletAddress &&
          currentSolanaNetwork == network &&
          AccountIdentity.accountKey == account;
      bool current() =>
          samePayer() &&
          canTransact &&
          transactionToken(mint)?.decimals == decimals;

      final primarySubmission = await service.guardPayment(
        sender: walletAddress,
        recipient: toAddress.trim(),
        mint: mint,
        units: units,
        stillCurrent: current,
        submit: () async {
          splSourceAccounts = isSol
              ? const <String, String>{}
              : _requireSources(
                  await service.getOwnedTokenAccountsForMint(
                    ownerAddress: walletAddress,
                    mint: mint,
                  ),
                  legs,
                );
          if (!current()) throw const MissingWalletToken();
          if (useExternalSigner) {
            if (isSol) {
              final tx = await service.buildTransferSolTransactionBase64(
                fromAddress: walletAddress,
                toAddress: toAddress,
                lamports: TokenAmounts.checkedInt(units),
              );
              return _submitUnsignedTransactionRecord(tx);
            } else {
              final tx =
                  await service.buildTransferSplTokenTransactionBase64Raw(
                fromAddress: walletAddress,
                mint: mint,
                toAddress: toAddress,
                rawAmount: units,
                decimals: decimals,
                sourceTokenAccount: splSourceAccounts['primary'],
              );
              return _submitUnsignedTransactionRecord(tx);
            }
          } else if (isSol) {
            return service.transferSol(
              toAddress: toAddress,
              lamports: TokenAmounts.checkedInt(units),
            );
          } else {
            return service.transferSplTokenRaw(
              mint: mint,
              toAddress: toAddress,
              rawAmount: units,
              decimals: decimals,
              sourceTokenAccount: splSourceAccounts['primary'],
            );
          }
        },
      );

      Future<SubmittedSolanaTransactionRecord> submitFeeTransfer({
        required String label,
        required String targetAddress,
        required BigInt feeAmount,
        String? sourceTokenAccount,
      }) async {
        if (useExternalSigner) {
          if (isSol) {
            final tx = await service.buildTransferSolTransactionBase64(
              fromAddress: walletAddress,
              toAddress: targetAddress,
              lamports: TokenAmounts.checkedInt(feeAmount),
            );
            return _submitUnsignedTransactionRecord(
              tx,
              metadata: {'label': label},
            );
          }
          final tx = await service.buildTransferSplTokenTransactionBase64Raw(
            fromAddress: walletAddress,
            mint: mint,
            toAddress: targetAddress,
            rawAmount: feeAmount,
            decimals: decimals,
            sourceTokenAccount: sourceTokenAccount,
          );
          return _submitUnsignedTransactionRecord(
            tx,
            metadata: {'label': label},
          );
        }

        final record = isSol
            ? await service.transferSol(
                toAddress: targetAddress,
                lamports: TokenAmounts.checkedInt(feeAmount),
              )
            : await service.transferSplTokenRaw(
                mint: mint,
                toAddress: targetAddress,
                rawAmount: feeAmount,
                decimals: decimals,
                sourceTokenAccount: sourceTokenAccount,
              );
        return SubmittedSolanaTransactionRecord(
          signature: record.signature,
          lastValidBlockHeight: record.lastValidBlockHeight,
          explorerUrl: record.explorerUrl,
          metadata: {
            ...record.metadata,
            'label': label,
          },
        );
      }

      final relatedTransactions = <WalletRelatedTransaction>[];
      final relatedWalletTransactions = <WalletTransaction>[];

      void addRelatedFeeTransaction({
        required String label,
        required double feeAmount,
        required String targetAddress,
        required SubmittedSolanaTransactionRecord submission,
      }) {
        final related = WalletRelatedTransaction(
          signature: submission.signature,
          label: label,
          token: tokenMeta.symbol,
          tokenMint: isSol ? 'native' : mint,
          amount: feeAmount,
          status: TransactionStatus.submitted,
          explorerUrl: submission.explorerUrl,
          metadata: {
            'isFeeTransfer': true,
            'decimals': decimals,
            'linkedPrimarySignature': primarySubmission.signature,
          },
        );
        relatedTransactions.add(related);
        relatedWalletTransactions.add(
          WalletTransaction(
            id: submission.signature,
            signature: submission.signature,
            explorerUrl: submission.explorerUrl,
            type: TransactionType.send,
            status: TransactionStatus.submitted,
            direction: WalletTransactionDirection.outgoing,
            finality: WalletTransactionFinality.unknown,
            token: tokenMeta.symbol,
            tokenMint: isSol ? 'native' : mint,
            assetKind: isSol
                ? WalletTransactionAssetKind.native
                : WalletTransactionAssetKind.spl,
            amount: feeAmount,
            amountOut: feeAmount,
            netAmount: -feeAmount,
            primaryCounterparty: targetAddress,
            fromAddress: walletAddress,
            toAddress: targetAddress,
            timestamp: submittedAt,
            lastValidBlockHeight: submission.lastValidBlockHeight,
            isOptimistic: true,
            assetChanges: [
              WalletTransactionAssetChange(
                symbol: tokenMeta.symbol,
                mint: isSol ? 'native' : mint,
                decimals: decimals,
                assetKind: isSol
                    ? WalletTransactionAssetKind.native
                    : WalletTransactionAssetKind.spl,
                amount: -feeAmount,
                direction: WalletTransactionDirection.outgoing,
                isPrimary: true,
                isFee: true,
                label: label,
                toAddress: targetAddress,
                counterparty: targetAddress,
              ),
            ],
            metadata: {
              'isFeeTransfer': true,
              'isLinkedSecondaryAction': true,
              'linkedPrimarySignature': primarySubmission.signature,
              'linkedLabel': label,
            },
          ),
        );
      }

      for (final (id, label, address) in [
        ('team_fee', 'Team fee', ApiKeys.kubusTeamWallet),
        ('treasury_fee', 'Treasury fee', ApiKeys.kubusTreasuryWallet),
      ]) {
        final raw = legs[id];
        if (raw == null) continue;
        if (!current()) {
          partialErrors.add('$label transfer stopped');
          continue;
        }
        try {
          final submission = await submitFeeTransfer(
            label: label,
            targetAddress: address,
            feeAmount: raw,
            sourceTokenAccount: splSourceAccounts[id],
          );
          addRelatedFeeTransaction(
            label: label,
            feeAmount: TokenAmounts.toDisplayDouble(raw, decimals),
            targetAddress: address,
            submission: submission,
          );
        } on SolanaSubmissionUnknown {
          feeUnknown = true;
        } catch (_) {
          partialErrors.add('$label transfer failed');
        }
      }

      final primaryTransaction = WalletTransaction(
        id: primarySubmission.signature,
        signature: primarySubmission.signature,
        explorerUrl: primarySubmission.explorerUrl,
        type: TransactionType.send,
        status: TransactionStatus.submitted,
        direction: WalletTransactionDirection.outgoing,
        finality: WalletTransactionFinality.unknown,
        token: tokenMeta.symbol,
        tokenMint: isSol ? 'native' : mint,
        assetKind: isSol
            ? WalletTransactionAssetKind.native
            : WalletTransactionAssetKind.spl,
        amount: amount,
        amountOut: amount,
        netAmount: -amount,
        primaryCounterparty: toAddress,
        fromAddress: walletAddress,
        toAddress: toAddress,
        timestamp: submittedAt,
        lastValidBlockHeight: primarySubmission.lastValidBlockHeight,
        isOptimistic: true,
        feeAmount: gasPrice,
        feeToken: 'SOL',
        feeTokenMint: 'native',
        gasFee: gasPrice,
        assetChanges: [
          WalletTransactionAssetChange(
            symbol: tokenMeta.symbol,
            mint: isSol ? 'native' : mint,
            decimals: decimals,
            assetKind: isSol
                ? WalletTransactionAssetKind.native
                : WalletTransactionAssetKind.spl,
            amount: -amount,
            direction: WalletTransactionDirection.outgoing,
            isPrimary: true,
            toAddress: toAddress,
            counterparty: toAddress,
          ),
        ],
        relatedTransactions: relatedTransactions,
        metadata: {
          ...?metadata,
          'feeTeam': feeTeam,
          'feeTreasury': feeTreasury,
          'partialErrors': partialErrors,
          if (feeUnknown) 'feeUnknown': true,
        },
      );

      if (samePayer()) {
        _rememberTransactionOverride(primaryTransaction);
        for (final transaction in relatedWalletTransactions) {
          _rememberTransactionOverride(transaction);
        }
        _transactions = _mergeTransactions(_transactions);
        notifyListeners();
      }

      try {
        if (samePayer()) {
          await refreshAfterSubmission();
        }
      } catch (_) {
        partialErrors.add('History refresh failed');
      }

      final mergedPrimary =
          _transactionOverridesBySignature[primarySubmission.signature] ??
              primaryTransaction;
      return WalletTransactionSubmissionResult(
        primaryTransaction: partialErrors.isEmpty
            ? mergedPrimary
            : mergedPrimary.copyWith(
                metadata: {
                  ...mergedPrimary.metadata,
                  'partialErrors': partialErrors,
                },
              ),
        relatedTransactions: relatedTransactions,
        metadata: {
          'partialErrors': partialErrors,
          if (feeUnknown) 'feeUnknown': true,
          'primarySignature': primarySubmission.signature,
        },
      );
    } catch (e) {
      _walletLog('sendTransaction failed (${e.runtimeType})');
      rethrow;
    }
  }

  Future<String> signMessage(String message) async {
    if (_reportWalletUnavailable()) return '';
    if (!canTransact) {
      throw StateError('A ready signer is required to sign messages.');
    }
    final encoded = base64Encode(utf8.encode(message));
    if (hasLocalSigner) {
      return _solanaWalletService!.signMessageBase64(encoded);
    }
    final externalSigner = ExternalWalletSignerService.instance;
    try {
      return await externalSigner.signMessageBase64(encoded);
    } catch (_) {
      if (!externalSigner.isConnected) await clearExternalSigner();
      rethrow;
    }
  }

  /// How long a wallet may leave a sign-in signature unanswered.
  static const Duration signInSignatureLimit = Duration(seconds: 90);

  Completer<String>? _signInSignature;
  bool _signInSignatureAbandoned = false;
  bool _signInSignatureRefused = false;

  /// A wallet is being asked to sign a sign-in; it may still be called off.
  bool get awaitingSignInSignature => _signInSignature != null;

  /// The last sign-in signature was called off or ran out of time. A flow
  /// that would ask again must not.
  bool get signInSignatureAbandoned => _signInSignatureAbandoned;

  /// The person said no in the wallet itself: nothing failed.
  bool get signInSignatureRefused => _signInSignatureRefused;

  /// Said by a flow as the person starts a new attempt.
  void resetSignInSignature() {
    _signInSignatureAbandoned = false;
    _signInSignatureRefused = false;
  }

  /// Calls the pending sign-in off: a later answer is never sent anywhere.
  void cancelSignInSignature() {
    final pending = _signInSignature;
    if (pending == null || pending.isCompleted) return;
    _signInSignatureAbandoned = true;
    pending.completeError(StateError('Wallet sign-in was cancelled.'));
  }

  Future<String> _signSignInMessage(String message) async {
    final answer = Completer<String>();
    _signInSignature = answer;
    resetSignInSignature();
    notifyListeners();
    unawaited(signMessage(message).then((signature) {
      if (!answer.isCompleted) answer.complete(signature);
    }, onError: (Object error, StackTrace stack) {
      if (answer.isCompleted) return;
      if (isCalledOffByPerson(error)) {
        _signInSignatureRefused = true;
        _signInSignatureAbandoned = true;
      }
      answer.completeError(error, stack);
    }));
    try {
      return await answer.future.timeout(signInSignatureLimit, onTimeout: () {
        _signInSignatureAbandoned = true;
        throw TimeoutException('Wallet signature', signInSignatureLimit);
      });
    } finally {
      if (identical(_signInSignature, answer)) {
        _signInSignature = null;
        notifyListeners();
      }
    }
  }

  TwoFactorRequiredException? _secondStep;
  String? _secondStepWallet;

  void _forgetSecondStep() {
    _secondStep = null;
    _secondStepWallet = null;
  }

  /// The question for the second step that the last signed sign-in of
  /// [walletAddress] met. A screen that can ask for the code takes it once.
  TwoFactorRequiredException? takeSecondStepChallenge(String walletAddress) {
    final challenge = _secondStep;
    if (challenge == null ||
        challenge.attempt?.current == false ||
        !WalletUtils.equals(_secondStepWallet, walletAddress) ||
        !DateTime.now().isBefore(challenge.expiresAt) ||
        !challenge.expiresAt.isAfter(DateTime.now())) {
      return null;
    }
    _secondStep = null;
    return challenge;
  }

  /// Renews or upgrades the signed-in account's session with its own wallet.
  /// False for any other wallet, and without a session, except where a person
  /// chose to sign in with this wallet ([allowUnauthenticatedSignIn]).
  Future<bool> ensureBackendSessionForActiveSigner({
    String? walletAddress,
    int? expectedAuthEpoch,
    bool allowUnauthenticatedSignIn = false,
  }) async {
    if (_reportWalletUnavailable()) return false;
    final targetWallet = (walletAddress ?? _currentWalletAddress ?? '').trim();
    if (targetWallet.isEmpty ||
        !canTransact ||
        !WalletUtils.equals(_currentWalletAddress, targetWallet)) {
      return false;
    }

    // A caller that names no session is bound by the API layer to the session
    // (epoch and account) current at this entry; a named one is checked here,
    // before the preferred wallet is touched.
    if (_isStaleAuthEpoch(expectedAuthEpoch, forWallet: targetWallet)) {
      return false;
    }

    try {
      AuthAttempt.active?.check();
      _secondStep = null;
      await _apiService.signedActions.ensureWalletSignedSession(
        walletAddress: targetWallet,
        allowUnauthenticatedSignIn: allowUnauthenticatedSignIn,
        signMessage: (message) {
          AuthAttempt.active?.check();
          return _signSignInMessage(message);
        },
        expectedEpoch: expectedAuthEpoch,
      );
      final authWallet =
          (_apiService.getCurrentAuthWalletAddress() ?? '').trim();
      return (_apiService.getAuthToken() ?? '').trim().isNotEmpty &&
          WalletUtils.equals(authWallet, targetWallet);
    } catch (e) {
      if (e is TwoFactorRequiredException && e.attempt?.current != false) {
        _secondStep = e;
        _secondStepWallet = targetWallet;
      }
      _walletLog(
          'ensureBackendSessionForActiveSigner failed (${e.runtimeType})');
      return false;
    }
  }

  Future<String> signTransactionBase64(String transactionBase64) async {
    if (_reportWalletUnavailable()) return '';
    if (!canTransact) {
      throw StateError('A ready signer is required to sign transactions.');
    }
    if (hasLocalSigner) {
      return _solanaWalletService!.signTransactionBase64(transactionBase64);
    }
    final externalSigner = ExternalWalletSignerService.instance;
    try {
      return await externalSigner.signTransactionBase64(transactionBase64);
    } catch (_) {
      if (!externalSigner.isConnected) await clearExternalSigner();
      rethrow;
    }
  }

  /// Both token arguments are holding mints, as in [previewSwapQuote].
  Future<WalletTransactionSubmissionResult?> swapTokens({
    required String fromToken,
    required String toToken,
    required double fromAmount,
    required double toAmount,
    double? slippage,
    SwapQuote? quote,
  }) async {
    if (_reportWalletUnavailable()) return null;
    if (!canTransact ||
        _currentWalletAddress == null ||
        _currentWalletAddress!.isEmpty) {
      throw Exception('Connect wallet before swapping');
    }
    if (fromAmount <= 0 || toAmount <= 0) {
      throw Exception('Swap amounts must be greater than zero');
    }

    try {
      final walletAddress = _currentWalletAddress!;
      final network = currentSolanaNetwork;
      final submittedAt = DateTime.now();
      final partialErrors = <String>[];
      final from = transactionToken(fromToken);
      final to = transactionToken(toToken);
      if (from == null ||
          to == null ||
          _currentWalletAddress != walletAddress) {
        throw const MissingWalletToken();
      }
      if (fromAmount > from.balance || from.routeMint == to.routeMint) {
        throw ArgumentError('Invalid swap');
      }
      final inputMint = from.routeMint;
      final outputMint = to.routeMint;
      final inputDecimals = from.decimals;
      final outputDecimals = to.decimals;
      final slippageBps =
          (((slippage ?? 0.005) * 10000).round()).clamp(1, 5000).toInt();
      final inputAmountRaw = TokenAmounts.checkedInt(
          TokenAmounts.fromDouble(fromAmount, inputDecimals));
      final account = AccountIdentity.accountKey;
      bool samePayer() =>
          currentWalletAddress == walletAddress &&
          currentSolanaNetwork == network &&
          AccountIdentity.accountKey == account;
      bool current() =>
          samePayer() &&
          canTransact &&
          transactionToken(fromToken)?.decimals == inputDecimals &&
          transactionToken(toToken)?.decimals == outputDecimals;
      final service = _solanaWalletService!;
      late final BackendWalletFeeSplitterConfigDto feeSplitterConfig;
      late final SwapQuote swapQuote;
      late final int totalPlatformFeeRaw, feeTeamRaw, feeTreasuryRaw;

      Future<SubmittedSolanaTransactionRecord> submitSwap() async {
        feeSplitterConfig = await _getWalletFeeSplitterConfig();
        final totalProtocolFeePct = feeSplitterConfig.totalFeePct;
        final swapPlatformFeeBps = feeSplitterConfig.platformFeeBps;
        swapQuote = quote ??
            await service.fetchSwapQuote(
              inputMint: inputMint,
              outputMint: outputMint,
              inputAmountRaw: inputAmountRaw,
              inputDecimals: inputDecimals,
              outputDecimals: outputDecimals,
              slippageBps: slippageBps,
              platformFeeBps: swapPlatformFeeBps,
            );
        if (swapQuote.platformFeeBps != swapPlatformFeeBps ||
            !swapQuote.matchesTrade(from, to, inputAmountRaw, slippageBps)) {
          throw StateError('Swap quote changed');
        }
        final estimatedOutputRaw = swapQuote.outputAmountRaw;
        totalPlatformFeeRaw = swapQuote.platformFeeAmountRaw > 0
            ? swapQuote.platformFeeAmountRaw
            : (totalProtocolFeePct > 0 && totalProtocolFeePct < 1
                ? TokenAmounts.checkedInt(BigInt.from((estimatedOutputRaw *
                        (totalProtocolFeePct / (1 - totalProtocolFeePct)))
                    .roundToDouble()))
                : 0);
        final splitRawAmounts = _splitPlatformFeeRawAmounts(
          totalPlatformFeeRaw: totalPlatformFeeRaw,
          teamShareBpsOfPlatformFee:
              feeSplitterConfig.teamShareBpsOfPlatformFee,
        );
        feeTeamRaw = splitRawAmounts['team'] ?? 0;
        feeTreasuryRaw = splitRawAmounts['treasury'] ?? 0;
        final feeSplitterProgram = feeSplitterConfig.isProgramMode
            ? FeeSplitterProgramInstructionRecord(
                programId: feeSplitterConfig.program!.programId,
                configAccountAddress: feeSplitterConfig.program!.configAccount,
                vaultAuthorityAddress:
                    feeSplitterConfig.program!.vaultAuthority,
                teamWalletAddress: feeSplitterConfig.teamWalletAddress,
                treasuryWalletAddress: feeSplitterConfig.treasuryWalletAddress,
                totalPlatformFeeAmountRaw: totalPlatformFeeRaw,
              )
            : null;
        final swapTx = await service.buildJupiterSwapTransactionBase64(
          userPublicKey: walletAddress,
          inputMint: inputMint,
          outputMint: outputMint,
          inputAmountRaw: inputAmountRaw,
          slippageBps: slippageBps,
          wrapAndUnwrapSol: from.isSol || to.isSol,
          quote: swapQuote,
          platformFeeBps: swapPlatformFeeBps,
          platformFeeOwnerAddress: feeSplitterConfig.feeVaultOwnerAddress,
          feeSplitterProgram: feeSplitterProgram,
        );
        if (!current()) throw const MissingWalletToken();
        return _submitUnsignedTransactionRecord(swapTx);
      }

      final primarySubmission = await service.guardPayment(
        sender: walletAddress,
        recipient: 'swap:$toToken',
        mint: fromToken,
        units: BigInt.from(inputAmountRaw),
        stillCurrent: current,
        submit: submitSwap,
      );
      final swapPlatformFeeBps = feeSplitterConfig.platformFeeBps;
      final estimatedOutput = swapQuote.outputAmount;
      final totalPlatformFee =
          _rawTokenAmountToUi(totalPlatformFeeRaw, outputDecimals);
      final feeTeam = _rawTokenAmountToUi(feeTeamRaw, outputDecimals);
      final feeTreasury = _rawTokenAmountToUi(feeTreasuryRaw, outputDecimals);
      final relatedTransactions = <WalletRelatedTransaction>[];
      BackendSwapFeeSettlementStatusDto? feeSettlementStatus;
      final settlementStatusLabel =
          feeSplitterConfig.effectiveMode == 'disabled' ? 'disabled' : null;
      final settlementStatusDetail =
          feeSplitterConfig.effectiveMode == 'disabled'
              ? feeSplitterConfig.disabledReason
              : null;

      if (feeSplitterConfig.isBackendFallbackMode && totalPlatformFeeRaw > 0) {
        try {
          if (!samePayer()) throw const MissingWalletToken();
          final hasBackendSession = await ensureBackendSessionForActiveSigner(
            walletAddress: walletAddress,
          );
          if (!hasBackendSession || !samePayer()) {
            throw Exception(
              'Wallet-signed backend session is required to settle swap fees.',
            );
          }
          feeSettlementStatus =
              await _apiService.walletSettlements.submitSwapFees(
            swapSignature: primarySubmission.signature,
            outputMintAddress: outputMint,
            platformFeeAccountAddress:
                primarySubmission.metadata['platformFeeAccount']?.toString(),
            platformFeeAmountRaw: '$totalPlatformFeeRaw',
            teamFeeAmountRaw: '$feeTeamRaw',
            treasuryFeeAmountRaw: '$feeTreasuryRaw',
          );
          if (feeSettlementStatus.isPending) {
            await Future<void>.delayed(const Duration(seconds: 2));
            feeSettlementStatus = await _apiService.walletSettlements
                .getSwapFeeSettlementStatus(primarySubmission.signature);
          }
          if (!feeSettlementStatus.isPending &&
              !feeSettlementStatus.isSettled) {
            partialErrors.add('Swap fee settlement failed');
          }
        } catch (_) {
          partialErrors.add('Swap fee settlement failed');
        }
      }

      final primaryTransaction = WalletTransaction(
        id: primarySubmission.signature,
        signature: primarySubmission.signature,
        explorerUrl: primarySubmission.explorerUrl,
        type: TransactionType.swap,
        status: TransactionStatus.submitted,
        direction: WalletTransactionDirection.swap,
        finality: WalletTransactionFinality.unknown,
        token: from.symbol,
        tokenMint: fromToken,
        assetKind: from.isSol
            ? WalletTransactionAssetKind.native
            : WalletTransactionAssetKind.spl,
        amount: fromAmount,
        amountIn: fromAmount,
        amountOut: estimatedOutput,
        primaryCounterparty: 'Jupiter',
        fromAddress: walletAddress,
        toAddress: walletAddress,
        timestamp: submittedAt,
        lastValidBlockHeight: primarySubmission.lastValidBlockHeight,
        isOptimistic: true,
        swapToToken: to.symbol,
        swapToAmount: estimatedOutput,
        assetChanges: [
          WalletTransactionAssetChange(
            symbol: from.symbol,
            mint: fromToken,
            decimals: inputDecimals,
            assetKind: from.isSol
                ? WalletTransactionAssetKind.native
                : WalletTransactionAssetKind.spl,
            amount: -fromAmount,
            direction: WalletTransactionDirection.outgoing,
            isPrimary: true,
            counterparty: 'Jupiter',
          ),
          WalletTransactionAssetChange(
            symbol: to.symbol,
            mint: toToken,
            decimals: outputDecimals,
            assetKind: to.isSol
                ? WalletTransactionAssetKind.native
                : WalletTransactionAssetKind.spl,
            amount: estimatedOutput,
            direction: WalletTransactionDirection.incoming,
            counterparty: 'Jupiter',
          ),
        ],
        relatedTransactions: relatedTransactions,
        metadata: {
          'slippage': slippage,
          'slippageBps': slippageBps,
          'expectedOut': estimatedOutput,
          'protocolFeeAtomic': true,
          'feeSettlementMode': feeSplitterConfig.effectiveMode,
          'feeSettlementRequestedMode': feeSplitterConfig.requestedMode,
          'platformFeeBps': swapPlatformFeeBps,
          'platformFeeAmount': totalPlatformFee,
          'platformFeeAmountRaw': totalPlatformFeeRaw,
          'platformFeeAccount':
              primarySubmission.metadata['platformFeeAccount'],
          'platformFeeOwnerAddress':
              primarySubmission.metadata['platformFeeOwnerAddress'],
          'feeTeam': feeTeam,
          'feeTeamRaw': feeTeamRaw,
          'feeTreasury': feeTreasury,
          'feeTreasuryRaw': feeTreasuryRaw,
          'feeSettlementStatus':
              feeSettlementStatus?.status ?? settlementStatusLabel,
          'feeSettlementDetail':
              feeSettlementStatus?.statusDetail ?? settlementStatusDetail,
          'feeSettlementSignature': feeSettlementStatus?.settlementSignature,
          'feeSettlementTransfers': feeSettlementStatus?.transfers
              .map(
                (transfer) => <String, dynamic>{
                  'transferKind': transfer.transferKind,
                  'amountRaw': transfer.amountRaw,
                  'status': transfer.status,
                  'signature': transfer.signature,
                  'sourceTokenAccount': transfer.sourceTokenAccount,
                  'destinationTokenAccount': transfer.destinationTokenAccount,
                  'mint': transfer.mint,
                  'error': transfer.error,
                },
              )
              .toList(growable: false),
          'quoteContextSlot': swapQuote.contextSlot,
          'quoteTimeTakenMs': swapQuote.timeTakenMs,
          'routePlan': swapQuote.routePlan,
          'rawRoute': swapQuote.rawRoute,
          'partialErrors': partialErrors,
        },
      );

      if (samePayer()) {
        _rememberTransactionOverride(primaryTransaction);
        _transactions = _mergeTransactions(_transactions);
        notifyListeners();
      }

      try {
        if (samePayer()) {
          await refreshAfterSubmission();
        }
      } catch (_) {
        partialErrors.add('History refresh failed');
      }

      final mergedPrimary =
          _transactionOverridesBySignature[primarySubmission.signature] ??
              primaryTransaction;
      return WalletTransactionSubmissionResult(
        primaryTransaction: partialErrors.isEmpty
            ? mergedPrimary
            : mergedPrimary.copyWith(
                metadata: {
                  ...mergedPrimary.metadata,
                  'partialErrors': partialErrors,
                },
              ),
        relatedTransactions: relatedTransactions,
        metadata: {
          'partialErrors': partialErrors,
          'primarySignature': primarySubmission.signature,
          'estimatedOutput': estimatedOutput,
          'platformFeeAmount': totalPlatformFee,
          'platformFeeAmountRaw': totalPlatformFeeRaw,
          'feeSettlementStatus':
              feeSettlementStatus?.status ?? settlementStatusLabel,
        },
      );
    } catch (e) {
      _walletLog('swapTokens failed (${e.runtimeType})');
      rethrow;
    }
  }

  Future<SwapQuote?> previewSwapQuote({
    required String fromToken,
    required String toToken,
    required double amount,
    double slippagePercent = 0.5,
  }) async {
    if (_reportWalletUnavailable()) return null;
    if (amount <= 0) {
      throw Exception('Amount must be greater than zero');
    }

    final from = transactionToken(fromToken);
    final to = transactionToken(toToken);
    if (from == null || to == null) throw const MissingWalletToken();
    if (from.routeMint == to.routeMint) throw ArgumentError('Invalid pair');

    final balance = from.balance;
    if (balance <= 0) {
      throw Exception('No balance available for $fromToken');
    }
    if (amount > balance) {
      throw Exception('Amount exceeds available $fromToken balance');
    }

    final inputDecimals = from.decimals;
    final outputDecimals = to.decimals;
    final rawAmount =
        TokenAmounts.checkedInt(TokenAmounts.fromDouble(amount, inputDecimals));
    if (rawAmount <= 0) {
      throw Exception('Amount too small for $fromToken');
    }

    final slippageBps = (slippagePercent * 100).round().clamp(1, 500);
    final feeSplitterConfig = await _getWalletFeeSplitterConfig();

    return _solanaWalletService!.fetchSwapQuote(
      inputMint: from.routeMint,
      outputMint: to.routeMint,
      inputAmountRaw: rawAmount,
      inputDecimals: inputDecimals,
      outputDecimals: outputDecimals,
      slippageBps: slippageBps,
      platformFeeBps: feeSplitterConfig.platformFeeBps,
    );
  }

  // Analytics methods
  Map<String, dynamic> getWalletAnalytics() {
    final totalTransactions = _transactions.length;
    final sentTransactions = getTransactionsByType(TransactionType.send).length;
    final receivedTransactions =
        getTransactionsByType(TransactionType.receive).length;
    final swapTransactions = getTransactionsByType(TransactionType.swap).length;

    final totalSent = getTransactionsByType(TransactionType.send)
        .fold<double>(0, (sum, tx) => sum + tx.amount);
    final totalReceived = getTransactionsByType(TransactionType.receive)
        .fold<double>(0, (sum, tx) => sum + tx.amount);

    return {
      'totalBalance': totalBalance,
      'totalTokens': _tokens.length,
      'totalTransactions': totalTransactions,
      'sentTransactions': sentTransactions,
      'receivedTransactions': receivedTransactions,
      'swapTransactions': swapTransactions,
      'totalSent': totalSent,
      'totalReceived': totalReceived,
      'tokensByType': {
        for (var type in TokenType.values)
          type.name: getTokensByType(type).length,
      },
    };
  }

  // A read begun before submission may still contain the old balance.
  Future<void> refreshAfterSubmission() => _loadData(fresh: true);

  Future<void> refreshData() async {
    if (_reportWalletUnavailable()) return;
    await _loadData();
  }

  // Wallet Management
  Future<Map<String, String>> createWallet({
    bool syncBackend = true,
  }) async {
    final solanaWalletService = _walletServiceForOperation();
    if (solanaWalletService == null) return const <String, String>{};
    await _requireLocalSecurityCleanupComplete(includePhrasePurge: true);
    _lastError = null;
    _sessionPhase = WalletSessionPhase.restoring;
    final mnemonic = solanaWalletService.generateMnemonic();
    final keyPair = await solanaWalletService.generateKeyPairFromMnemonic(
      mnemonic,
      accountIndex: 0,
      changeIndex: 0,
      pathType: DerivationPathType.standard,
    );
    try {
      final hdKeyPair = await Ed25519HDKeyPair.fromMnemonic(
        mnemonic,
        account: 0,
        change: 0,
      );
      solanaWalletService.setActiveKeyPair(hdKeyPair);
      _walletLog('active keypair set for newly created wallet');
    } catch (e) {
      _walletLog(
          'failed to set active keypair for new wallet (${e.runtimeType})');
    }

    final address = keyPair.publicKey.trim();
    if (address.isEmpty) {
      throw StateError('Generated wallet did not include a public address.');
    }

    _currentWalletAddress = address;
    _sessionWalletAuthorityBlocked = false;
    await clearExternalSigner(notify: false);
    _setEncryptedWalletBackupDefinition(null);
    SolanaWalletConnectService.instance.updateActiveWalletAddress(address);
    // Persist address for other providers/screens
    try {
      await _persistWalletIdentity(address);
      _setPreferredWalletForIdentity(address);
    } catch (e) {
      _walletLog('failed to persist wallet address: $e');
    }

    // Cache mnemonic for reuse
    try {
      _recoveryPhraseStorageFailed = !await _cacheMnemonic(mnemonic);
    } catch (_) {
      _recoveryPhraseStorageFailed = true;
    }
    try {
      await setMnemonicBackupRequired(
        required: true,
        walletAddress: address,
      );
    } catch (e) {
      _walletLog('createWallet: failed to persist backup-required flag: $e');
      _mnemonicBackupRequiredForAuthority = true;
    }

    _clearLastError();
    notifyListeners();
    // Only the active foreground flow can request authentication after
    // confirmation. A late balance failure must not start a second sync.
    _loadData(fresh: true, syncBackend: syncBackend).ignore();

    return {
      'mnemonic': mnemonic,
      'address': address,
    };
  }

  Future<String> deriveWalletAddressFromMnemonic(String mnemonic) async {
    if (_reportWalletUnavailable()) return '';
    final normalizedMnemonic = WalletUtils.normalizeRecoveryPhrase(mnemonic);
    final derived =
        await _solanaWalletService!.derivePreferredKeyPair(normalizedMnemonic);
    return derived.address;
  }

  Future<String> importWalletFromMnemonic(
    String mnemonic, {
    DerivedKeyPairResult? preDerived,
    bool markBackedUp = true,
    bool syncBackend = true,
    int? expectedAuthEpoch,
    AccountCacheScope? accountScope,
    bool Function()? sessionStillValid,
  }) async {
    final solanaWalletService = _walletServiceForOperation();
    if (solanaWalletService == null) return '';
    await _requireLocalSecurityCleanupComplete(includePhrasePurge: true);
    final normalizedMnemonic = WalletUtils.normalizeRecoveryPhrase(mnemonic);
    _walletLog('importWalletFromMnemonic start');
    bool sessionCurrent({String? forWallet}) {
      if (sessionStillValid != null) return sessionStillValid();
      if (accountScope != null) return accountScope.isCurrent;
      return !_isStaleAuthEpoch(expectedAuthEpoch, forWallet: forWallet);
    }

    _WalletImportRollbackSnapshot? rollbackSnapshot;
    Future<void> ensureSessionCurrent({String? forWallet}) async {
      if (sessionCurrent(forWallet: forWallet)) return;
      if (rollbackSnapshot != null && forWallet != null) {
        await _rollbackWalletImportIfCurrent(
          rollbackSnapshot,
          solanaWalletService,
          forWallet,
        );
      }
      throw StateError('Authentication request belongs to an ended session');
    }

    await ensureSessionCurrent();
    // The load and sync below are bound to the session current now even for a
    // caller that passed no epoch, scope, or session check.
    final bindEpoch = expectedAuthEpoch ?? _apiService.authSessionEpoch;
    final bindAccount = _apiService.pendingAuthAccountKey;

    if (!solanaWalletService.validateMnemonic(normalizedMnemonic)) {
      throw Exception('Invalid mnemonic phrase');
    }

    final derived = preDerived ??
        await solanaWalletService.derivePreferredKeyPair(
          normalizedMnemonic,
        );
    await ensureSessionCurrent(forWallet: derived.address);
    final typedPhraseMayConfirmBackup = markBackedUp
        ? await _typedPhraseMayConfirmBackup(derived.address)
        : false;
    await ensureSessionCurrent(forWallet: derived.address);
    final accountBoundRecovery =
        accountScope != null || sessionStillValid != null;
    if (accountBoundRecovery || expectedAuthEpoch != null) {
      rollbackSnapshot =
          await _captureWalletImportSnapshot(solanaWalletService);
    }
    await ensureSessionCurrent(forWallet: derived.address);
    _lastError = null;
    _sessionPhase = WalletSessionPhase.restoring;
    bool recoverySessionStillValid() =>
        sessionStillValid?.call() ??
        (accountScope?.isCurrent ??
            !_isStaleAuthEpoch(expectedAuthEpoch, forWallet: derived.address));
    try {
      solanaWalletService.setActiveKeyPair(derived.hdKeyPair);
      _walletLog('active keypair set for imported wallet');
    } catch (e) {
      _walletLog('failed to set active keypair for imported wallet: $e');
    }
    _currentWalletAddress = derived.address;
    _sessionWalletAuthorityBlocked = false;
    await clearExternalSigner(notify: false);
    await ensureSessionCurrent(forWallet: derived.address);
    _setEncryptedWalletBackupDefinition(null);
    SolanaWalletConnectService.instance
        .updateActiveWalletAddress(_currentWalletAddress);
    // Wallet address set.
    await ensureSessionCurrent(forWallet: derived.address);

    // Save to SharedPreferences for profile provider
    try {
      await _persistWalletIdentity(
        _currentWalletAddress!,
        expectedAuthEpoch: accountBoundRecovery ? null : bindEpoch,
        sessionStillValid:
            accountBoundRecovery ? recoverySessionStillValid : null,
      );
      await ensureSessionCurrent(forWallet: derived.address);
      _setPreferredWalletForIdentity(
        _currentWalletAddress!,
        expectedAuthEpoch: accountBoundRecovery ? null : bindEpoch,
        sessionStillValid:
            accountBoundRecovery ? recoverySessionStillValid : null,
      );
      _walletLog('wallet address saved to SharedPreferences');
    } catch (e) {
      _walletLog('failed to save wallet address to SharedPreferences: $e');
    }

    // Notify immediately that we have an address
    notifyListeners();

    // Load the imported wallet from blockchain
    try {
      _walletLog('loading wallet data');
      await _loadData(
        authEpoch: accountBoundRecovery ? null : bindEpoch,
      );
      _walletLog('wallet data loaded');
    } catch (e) {
      _walletLog('error loading wallet data: $e');
      // Even if loading fails, we have the address
    }
    await ensureSessionCurrent(forWallet: derived.address);

    if (syncBackend && _currentWalletAddress != null) {
      var synced = true;
      try {
        // The same account may have renewed its token while the balances loaded:
        // that is still the session this import belongs to.
        final sameAccount = bindAccount.isNotEmpty &&
            _apiService.pendingAuthAccountKey == bindAccount;
        synced = await _syncBackendData(
          _currentWalletAddress!,
          expectedAuthEpoch:
              accountBoundRecovery || sameAccount ? null : bindEpoch,
        );
        _walletLog('backend data synced');
      } catch (e) {
        _walletLog('error syncing backend data: $e');
      }
      if (!synced && expectedAuthEpoch != null) {
        await ensureSessionCurrent(forWallet: derived.address);
        throw StateError('Authentication request belongs to an ended session');
      }
    }
    await ensureSessionCurrent(forWallet: derived.address);

    // Keep the signer usable for this run if storage refuses the phrase.
    var phraseStored = false;
    try {
      phraseStored = await _cacheMnemonic(
        normalizedMnemonic,
        sessionStillValid: recoverySessionStillValid,
      );
    } catch (e) {
      _walletLog('error caching mnemonic: $e');
    }
    await ensureSessionCurrent(forWallet: derived.address);
    if (markBackedUp && phraseStored && typedPhraseMayConfirmBackup) {
      try {
        await _markWalletSaved(derived.address, recoverySessionStillValid);
      } catch (e) {
        _walletLog(
            'importWalletFromMnemonic: failed to mark backup complete: $e');
      }
      await ensureSessionCurrent(forWallet: derived.address);
    } else if (markBackedUp || !phraseStored) {
      try {
        await setMnemonicBackupRequired(
          required: true,
          walletAddress: derived.address,
          expectedAuthEpoch: accountBoundRecovery ? null : bindEpoch,
          expectedAccountKey: bindAccount,
        );
      } catch (e) {
        _walletLog(
            'importWalletFromMnemonic: failed to keep backup required: ${e.runtimeType}');
        if (WalletUtils.equals(derived.address, _currentWalletAddress)) {
          _mnemonicBackupRequiredForAuthority = true;
        }
      }
      await ensureSessionCurrent(forWallet: derived.address);
    }

    // Final notification to update all listeners
    _walletLog('wallet import complete');
    _clearLastError();
    notifyListeners();

    return _currentWalletAddress!;
  }

  /// Runs [operation] with account-link suppression so the wallet stays a
  /// purely local signer: no wallet identity prefs, no preferred-wallet auth
  /// routing change, no backend register/login. Used by onboarding
  /// WalletConnect before the strict bind-wallet transaction verifies the
  /// link against the signed-in account.
  Future<T> _runWalletOperationForAccountLink<T>(
    Future<T> Function() operation,
  ) async {
    if (_suppressAccountLinkIdentityPersistence) {
      throw StateError('A wallet operation is already in progress.');
    }
    _suppressAccountLinkIdentityPersistence = true;
    try {
      return await operation();
    } finally {
      _suppressAccountLinkIdentityPersistence = false;
    }
  }

  // The signer and its single recovery slot outlive the onboarding page.
  // Keep the creation future even if a waiter times out or leaves.
  Future<String>? _linkCreation;
  String? _linkCreator;

  Future<String> createOrResumeAccountWallet(
    String account, {
    AuthAttempt? attempt,
  }) async {
    final owner = attempt ?? AuthAttempt();
    final ownerAccount = _apiService.authAccountKey;
    if (account.isEmpty ||
        !owner.current ||
        owner.account != account ||
        ownerAccount != account) {
      throw const ConfirmationExpiredException();
    }
    final pending = _linkCreation;
    if (pending != null) {
      if (_linkCreator != account) throw UnsavedRecoveryPhraseException();
      owner.check();
      return pending;
    }
    _linkCreator = account;
    final creation = _linkCreation = () async {
      final resumed = await _resumeLinkWallet(account, owner);
      owner.check();
      return resumed ?? await createWalletForAccountLink();
    }();
    try {
      final address = await creation;
      return address;
    } finally {
      if (identical(_linkCreation, creation)) {
        _linkCreation = null;
        _linkCreator = null;
      }
    }
  }

  /// Brings back the wallet an earlier link step made for [account]: a step that
  /// was refused, or an app that was closed, never leads to a second wallet.
  Future<String?> _resumeLinkWallet(String account, AuthAttempt owner) =>
      _runWalletOperationForAccountLink(() async {
        final phrase = (await readCachedMnemonic() ?? '').trim();
        owner.check();
        if (_recoveryPhraseStorageFailed) {
          throw const WalletRecoveryPhraseStorageException();
        }
        final address = phrase.isEmpty ? '' : await _walletOfPhrase(phrase);
        if (account.isEmpty ||
            address.isEmpty ||
            await _linkWalletMadeFor(address) != account ||
            _apiService.authAccountKey != account) {
          return null;
        }
        owner.check();
        final derived =
            await _solanaWalletService!.derivePreferredKeyPair(phrase);
        owner.check();
        await clearExternalSigner(notify: false);
        owner.check();
        _solanaWalletService.setActiveKeyPair(derived.hdKeyPair);
        _currentWalletAddress = address;
        _sessionWalletAuthorityBlocked = false;
        final required = await _readMnemonicBackupRequired(address);
        final backedUp = await _readMnemonicBackedUp(address);
        if (!required && !backedUp) {
          try {
            await setMnemonicBackupRequired(
              required: true,
              walletAddress: address,
              expectedAuthEpoch: _apiService.authSessionEpoch,
              expectedAccountKey: account,
            );
          } catch (e) {
            _walletLog(
                'account-link resume: backup-required flag failed: ${e.runtimeType}');
            _mnemonicBackupRequiredForAuthority = true;
          }
        } else {
          _mnemonicBackupRequiredForAuthority = required;
        }
        SolanaWalletConnectService.instance.updateActiveWalletAddress(address);
        _clearLastError();
        notifyListeners();
        return address;
      });

  /// Stores a phrase and reads it back: only a wallet whose phrase this device
  /// really holds may be linked. When it does not, the earlier phrase stays.
  Future<void> _storeLinkPhrase(String phrase, AuthAttempt owner) async {
    late final _MnemonicCacheSnapshot before;
    try {
      before = await _snapshotMnemonicCache();
    } catch (_) {
      _recoveryPhraseStorageFailed = true;
      owner.check();
      throw const WalletRecoveryPhraseStorageException();
    }
    owner.check();
    final stored =
        await _cacheMnemonic(phrase, sessionStillValid: () => owner.current);
    if (!stored) {
      try {
        await _restoreMnemonicCache(before);
      } catch (_) {}
      owner.check();
      throw const WalletRecoveryPhraseStorageException();
    }
    owner.check();
  }

  /// A typed phrase can count as a separate saved copy only when this device
  /// did not already hold the same wallet's unconfirmed phrase.
  Future<bool> _typedPhraseMayConfirmBackup(String walletAddress) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      if (prefs.getBool(pendingMnemonicPurgeKey) == true) return false;
      final cached = await _snapshotMnemonicCache();
      final phrase = (cached.phrase ?? '').trim();
      if (phrase.isEmpty) return true;
      final cachedWallet = await _walletOfPhrase(phrase);
      if (!WalletUtils.equals(cachedWallet, walletAddress)) return true;
      return await _isWalletKnownSaved(walletAddress);
    } catch (e) {
      _walletLog('could not check prior local phrase (${e.runtimeType})');
      return false;
    }
  }

  /// Creates a local wallet for account-link flows: signer material and a
  /// cached mnemonic only. Never calls backend register/login, never persists
  /// wallet identity prefs, never loads wallet/backend data (`_loadData` and
  /// `_syncBackendData` are off-limits until the strict bind verifies).
  Future<String> createWalletForAccountLink() {
    if (_reportWalletUnavailable()) return Future<String>.value('');
    return _runWalletOperationForAccountLink(() async {
      final owner = AuthAttempt();
      await _requireLocalSecurityCleanupComplete(includePhrasePurge: true);
      try {
        await _snapshotMnemonicCache();
      } catch (e) {
        _recoveryPhraseStorageFailed = true;
        _walletLog(
          'account-link create: failed to read recovery phrase (${e.runtimeType})',
        );
        throw const WalletRecoveryPhraseStorageException();
      }
      if (_mnemonicBackupRequiredForAuthority ||
          await isMnemonicBackupRequired() ||
          (await getCachedMnemonicDeletionRisk()).mayBeLost) {
        throw UnsavedRecoveryPhraseException();
      }
      owner.check();
      final mnemonic = _solanaWalletService!.generateMnemonic();
      final keyPair = await _solanaWalletService.generateKeyPairFromMnemonic(
        mnemonic,
        accountIndex: 0,
        changeIndex: 0,
        pathType: DerivationPathType.standard,
      );
      final address = keyPair.publicKey.trim();
      if (address.isEmpty) {
        throw StateError('Created wallet did not return an address.');
      }
      owner.check();
      SharedPreferences? linkPrefs;
      String? previousLinkRecord;
      if (owner.account.isNotEmpty) {
        linkPrefs = await SharedPreferences.getInstance();
        previousLinkRecord =
            linkPrefs.getString(PreferenceKeys.linkWalletMadeForV1);
        bool recorded;
        try {
          recorded = await linkPrefs.setString(
              PreferenceKeys.linkWalletMadeForV1, '$address|${owner.account}');
        } catch (_) {
          recorded = false;
        }
        if (!recorded) {
          _recoveryPhraseStorageFailed = true;
          throw const WalletRecoveryPhraseStorageException();
        }
      }
      try {
        await _storeLinkPhrase(mnemonic, owner);
      } on WalletRecoveryPhraseStorageException {
        if (linkPrefs != null) {
          try {
            if (previousLinkRecord == null) {
              await linkPrefs.remove(PreferenceKeys.linkWalletMadeForV1);
            } else {
              await linkPrefs.setString(
                PreferenceKeys.linkWalletMadeForV1,
                previousLinkRecord,
              );
            }
          } catch (e) {
            _walletLog(
              'account-link create: failed to restore resume record: '
              '${e.runtimeType}',
            );
          }
        }
        rethrow;
      }
      try {
        final hdKeyPair = await Ed25519HDKeyPair.fromMnemonic(
          mnemonic,
          account: 0,
          change: 0,
        );
        owner.check();
        _solanaWalletService.setActiveKeyPair(hdKeyPair);
      } catch (e) {
        _walletLog(
            'account-link create: failed to set active keypair: ${e.runtimeType}');
      }
      owner.check();
      await clearExternalSigner(notify: false);
      owner.check();
      _setEncryptedWalletBackupDefinition(null);
      _currentWalletAddress = address;
      _sessionWalletAuthorityBlocked = false;
      SolanaWalletConnectService.instance.updateActiveWalletAddress(address);
      try {
        await setMnemonicBackupRequired(
            required: true,
            walletAddress: address,
            expectedAuthEpoch: _apiService.authSessionEpoch,
            expectedAccountKey: owner.account);
      } catch (e) {
        _walletLog(
            'account-link create: backup-required flag failed: ${e.runtimeType}');
      }
      owner.check();
      _clearLastError();
      notifyListeners();
      return address;
    });
  }

  /// Imports a local wallet for account-link flows: derives signer material
  /// from the phrase only. Never calls backend register/login, never persists
  /// wallet identity prefs, never loads wallet/backend data.
  Future<String> importWalletForAccountLink(String mnemonic) {
    if (_reportWalletUnavailable()) return Future<String>.value('');
    return _runWalletOperationForAccountLink(() async {
      final owner = AuthAttempt();
      await _requireLocalSecurityCleanupComplete(includePhrasePurge: true);
      owner.check();
      final normalizedMnemonic = WalletUtils.normalizeRecoveryPhrase(mnemonic);
      if (!_solanaWalletService!.validateMnemonic(normalizedMnemonic)) {
        throw Exception('Invalid mnemonic phrase');
      }
      final derived =
          await _solanaWalletService.derivePreferredKeyPair(normalizedMnemonic);
      final typedPhraseMayConfirmBackup =
          await _typedPhraseMayConfirmBackup(derived.address);
      final sameWallet =
          WalletUtils.equals(derived.address, _currentWalletAddress);
      if (!sameWallet &&
              (_linkCreation != null || await isMnemonicBackupRequired()) ||
          (await getCachedMnemonicDeletionRisk(replacedBy: derived.address))
              .mayBeLost) {
        throw UnsavedRecoveryPhraseException();
      }
      owner.check();
      await _storeLinkPhrase(normalizedMnemonic, owner);
      try {
        _solanaWalletService.setActiveKeyPair(derived.hdKeyPair);
      } catch (e) {
        _walletLog(
            'account-link import: failed to set active keypair: ${e.runtimeType}');
      }
      await clearExternalSigner(notify: false);
      owner.check();
      _setEncryptedWalletBackupDefinition(null);
      _currentWalletAddress = derived.address;
      _sessionWalletAuthorityBlocked = false;
      SolanaWalletConnectService.instance
          .updateActiveWalletAddress(derived.address);
      if (typedPhraseMayConfirmBackup) {
        try {
          await _markWalletSaved(derived.address, () => owner.current);
        } catch (e) {
          _walletLog(
              'account-link import: backup flag failed: ${e.runtimeType}');
        }
      } else {
        try {
          await setMnemonicBackupRequired(
            required: true,
            walletAddress: derived.address,
            expectedAuthEpoch: _apiService.authSessionEpoch,
            expectedAccountKey: owner.account,
          );
        } catch (e) {
          _walletLog(
              'account-link import: backup-required flag failed: ${e.runtimeType}');
          _mnemonicBackupRequiredForAuthority = true;
        }
      }
      owner.check();
      _clearLastError();
      notifyListeners();
      return derived.address;
    });
  }

  /// Connects an external wallet for account-link flows: binds the external
  /// signer locally only. Never calls backend register/login, never persists
  /// wallet identity prefs, never loads wallet/backend data.
  Future<String> connectExternalWalletForAccountLink(BuildContext context) {
    if (_reportWalletUnavailable()) return Future<String>.value('');
    return _runWalletOperationForAccountLink(() async {
      final owner = AuthAttempt();
      if (_linkCreation != null ||
          await isMnemonicBackupRequired() ||
          (await getCachedMnemonicDeletionRisk()).mayBeLost) {
        throw UnsavedRecoveryPhraseException();
      }
      owner.check();
      if (!context.mounted) throw StateError('Wallet step closed');
      final signer = ExternalWalletSignerService.instance;
      final result = await signer.connect(context);
      owner.check();
      final address = result.address.trim();
      if (address.isEmpty) {
        if (signer.isConnectionCurrent(result)) await signer.disconnect();
        throw StateError('External wallet did not return an address.');
      }
      try {
        _storeExternalSignerBinding(
          signer: signer,
          address: address,
          walletName: result.walletName,
          connectionResult: result,
        );
      } catch (_) {
        if (signer.isConnectionCurrent(result)) await signer.disconnect();
        rethrow;
      }
      final activeSignerAddress =
          (_solanaWalletService!.activePublicKey ?? '').trim();
      if (activeSignerAddress.isNotEmpty &&
          !WalletUtils.equals(activeSignerAddress, address)) {
        _solanaWalletService.clearActiveKeyPair();
        _cachedDerivedCandidate = null;
      }
      _currentWalletAddress = address;
      _sessionWalletAuthorityBlocked = false;
      SolanaWalletConnectService.instance.updateActiveWalletAddress(address);
      _clearLastError();
      notifyListeners();
      return address;
    });
  }

  Future<void> connectWalletWithAddress(String address) async {
    if (_reportWalletUnavailable()) return;
    await setReadOnlyWalletIdentity(
      address,
      loadData: true,
      syncBackend: true,
    );
  }

  /// Drops everything in memory that belongs to the signed-in ACCOUNT
  /// (token/transaction lists and the achievement token total).
  /// Shared by [disconnectWallet] and [clearAccountSessionKeepWallet] so the two
  /// cannot drift.
  void _clearAccountData() {
    _loadSequence++;
    _walletDataLoad = null;
    _walletDataLoadKey = null;
    _walletDataLoadedAt = null;
    _walletDataLoadedKey = null;
    _isLoading = false;
    _transactionOverridesBySignature.clear();
    _tokens.clear();
    _transactions.clear();
    _achievementTokenTotal = 0.0;
    _clearWalletRecoveryPasskeyState();
  }

  /// Ends the in-memory account session after the backend ended it (a suspended
  /// account) WITHOUT touching the wallet: keys, cached recovery phrase, the
  /// connected signer and the persisted wallet identity all stay as they were.
  /// The retained signer cannot sign until a wallet session is restored.
  /// Nothing of the previous account remains visible to the next sign-in.
  Future<void> clearAccountSessionKeepWallet() async {
    _clearAccountData();
    _clearAccountShellState();
    _sessionWalletAuthorityBlocked = true;
    _clearLastError();
    notifyListeners();
  }

  Future<void> disconnectWallet({
    bool preserveAuthenticatedWallet = true,
    bool withinCleanup = false,
  }) async {
    if (!AppConfig.web3Enabled) {
      _resetAccountWalletLinkPhase();
      _currentWalletAddress = null;
      _mnemonicBackupRequiredForAuthority = false;
      _wallet = null;
      _clearAccountData();
      _clearAccountShellState();
      _clearEncryptedWalletBackupState();
      _cachedDerivedCandidate = null;
      _cancelImportRetry();
      _apiService.setPreferredWalletAddress(null, persist: false);
      _sessionPhase = WalletSessionPhase.ready;
      _lastError = null;
      notifyListeners();
      return;
    }
    if (withinCleanup) {
      await _disconnectWalletInCleanup(
        preserveAuthenticatedWallet: preserveAuthenticatedWallet,
      );
      return;
    }
    await AccountIdentity.runCleanup(AccountCleanupKind.records, () async {
      AccountIdentity.notifyListenersChanged();
      await AccountIdentity.purgeChangedAccount();
      await _disconnectWalletInCleanup(
        preserveAuthenticatedWallet: preserveAuthenticatedWallet,
      );
    });
  }

  Future<void> _disconnectWalletInCleanup({
    required bool preserveAuthenticatedWallet,
  }) async {
    _resetAccountWalletLinkPhase();
    _mnemonicBackupRequiredForAuthority = false;
    notifyListeners();
    final fallbackWallet = preserveAuthenticatedWallet
        ? await _resolveAuthenticatedWalletAddress()
        : null;

    // Said before anything is taken away: an app closed halfway through a
    // disconnect must not bring the signer back from the cached phrase.
    _linkCreation = null;
    _desiredCachedMnemonic = null;
    await _setPendingMnemonicPurge(true);
    _solanaWalletService!.clearActiveKeyPair();
    SolanaWalletConnectService.instance.updateActiveWalletAddress(null);
    await clearExternalSigner(notify: false);
    _currentWalletAddress = null;
    _mnemonicBackupRequiredForAuthority = false;
    _wallet = null;
    _clearAccountData();
    _cachedDerivedCandidate = null;
    _clearEncryptedWalletBackupState();
    try {
      await _clearPersistedWalletIdentity();
    } catch (e) {
      _walletLog('disconnectWallet: failed to clear wallet identity: $e');
    }
    // Clear cached mnemonic on explicit disconnect for security
    try {
      final purged = await clearCachedMnemonic();
      // The durable marker remains until reconciliation confirms the purge.
      if (!purged) {
        _walletLog('cached mnemonic purge remains pending');
      } else {
        final prefs = await SharedPreferences.getInstance();
        await prefs.remove(PreferenceKeys.linkWalletMadeForV1);
      }
    } catch (_) {}
    // Cancel any pending import retry timers
    try {
      _cancelImportRetry();
      _importRetryAttempts = 0;
    } catch (_) {}

    try {
      await SolanaWalletConnectService.instance
          .disconnect()
          .timeout(const Duration(seconds: 2));
    } catch (e) {
      _walletLog('disconnectWallet: walletconnect cleanup failed: $e');
    }
    try {
      await ExternalWalletSignerService.instance
          .disconnect()
          .timeout(const Duration(seconds: 2));
    } catch (e) {
      _walletLog('disconnectWallet: external signer cleanup failed: $e');
    }

    final nextWallet = (fallbackWallet ?? '').trim();
    if (nextWallet.isNotEmpty) {
      _currentWalletAddress = nextWallet;
      try {
        _mnemonicBackupRequiredForAuthority =
            await _readMnemonicBackupRequired(nextWallet);
      } catch (_) {
        _mnemonicBackupRequiredForAuthority = true;
      }
      SolanaWalletConnectService.instance.updateActiveWalletAddress(nextWallet);
      try {
        await _persistWalletIdentity(nextWallet);
      } catch (e) {
        _walletLog('disconnectWallet: failed to persist read-only wallet: $e');
      }
      _apiService.setPreferredWalletAddress(nextWallet, persist: false);
      await _loadData();
      _clearLastError();
    } else {
      _apiService.setPreferredWalletAddress(null);
      _clearAccountShellState();
      _sessionPhase = WalletSessionPhase.ready;
      _lastError = null;
    }
    notifyListeners();
  }

  // Solana-specific methods
  Future<void> requestAirdrop(double amount) async {
    if (_reportWalletUnavailable()) return;
    if (_currentWalletAddress == null) {
      throw Exception('No wallet connected');
    }

    await _solanaWalletService!
        .requestAirdrop(_currentWalletAddress!, amount: amount);

    // Refresh wallet data after airdrop
    await refreshData();
  }

  String get currentSolanaNetwork => _solanaWalletService?.currentNetwork ?? '';

  @override
  void dispose() {
    AccountIdentity.removeListener(_forgetSecondStep);
    AccountIdentity.removeAnotherAccountListener(_holdWalletOfEarlierAccount);
    _stopListeningForExternalSignerInvalidation();
    super.dispose();
  }
}
