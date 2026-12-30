import 'package:art_kubus/config/config.dart';
import 'package:art_kubus/l10n/app_localizations.dart';
import 'package:art_kubus/providers/wallet_provider.dart';
import 'package:art_kubus/utils/wallet_presentation_state.dart';
import 'package:flutter/foundation.dart';

class WalletBackupStatusSnapshot {
  const WalletBackupStatusSnapshot({
    required this.walletAddress,
    required this.isSignedIn,
    required this.hasWalletIdentity,
    required this.hasSigner,
    required this.isReadOnlySession,
    required this.mnemonicBackupRequired,
    this.mnemonicBackupConfirmed = false,
    required this.hasEncryptedServerBackup,
    required this.hasPasskeyProtection,
    this.encryptedBackupStatusKnown = true,
    this.resolved = true,
  });

  /// Nothing has been resolved yet: the copy stays neutral and never reads as
  /// "no wallet" or "restore" before the account's wallet linkage is known.
  const WalletBackupStatusSnapshot.pending()
      : walletAddress = null,
        isSignedIn = false,
        hasWalletIdentity = false,
        hasSigner = false,
        isReadOnlySession = false,
        mnemonicBackupRequired = false,
        mnemonicBackupConfirmed = false,
        hasEncryptedServerBackup = false,
        hasPasskeyProtection = false,
        encryptedBackupStatusKnown = true,
        resolved = false;

  const WalletBackupStatusSnapshot.noWallet()
      : walletAddress = null,
        isSignedIn = false,
        hasWalletIdentity = false,
        hasSigner = false,
        isReadOnlySession = false,
        mnemonicBackupRequired = false,
        mnemonicBackupConfirmed = false,
        hasEncryptedServerBackup = false,
        hasPasskeyProtection = false,
        encryptedBackupStatusKnown = true,
        resolved = true;

  final String? walletAddress;

  /// Whether an account is signed in: the profile provider's answer, passed
  /// in. A device with no wallet reads as "account only" by it.
  final bool isSignedIn;
  final bool hasWalletIdentity;
  final bool hasSigner;
  final bool isReadOnlySession;
  final bool mnemonicBackupRequired;
  final bool mnemonicBackupConfirmed;
  final bool hasEncryptedServerBackup;
  final bool hasPasskeyProtection;
  final bool encryptedBackupStatusKnown;
  final bool resolved;

  bool get encryptedBackupRequirementSatisfiedForGating =>
      hasEncryptedServerBackup || !encryptedBackupStatusKnown;

  bool get needsSignerRestore => hasWalletIdentity && !hasSigner;

  /// [linkagePending] is the live linkage state from
  /// [WalletPresentationStateResolver.linkagePendingFor]. While it is pending
  /// and no wallet identity is known, nothing can honestly be said about
  /// wallet absence, so the copy is the neutral loading state.
  _WalletBackupStatusKind _statusKind({required bool linkagePending}) {
    if (!resolved) {
      return _WalletBackupStatusKind.loading;
    }
    if (!hasWalletIdentity) {
      if (linkagePending) {
        return _WalletBackupStatusKind.loading;
      }
      // A wallet is optional for an account. Nothing exists to restore here,
      // so this is never a restore state. Who is signed in is the profile
      // provider's answer, passed in as [isSignedIn].
      if (isSignedIn) {
        return _WalletBackupStatusKind.walletless;
      }
      return _WalletBackupStatusKind.noWallet;
    }
    if (needsSignerRestore && hasEncryptedServerBackup) {
      return _WalletBackupStatusKind.encryptedBackupRestoreAvailable;
    }
    if (needsSignerRestore) {
      return _WalletBackupStatusKind.readOnly;
    }
    if (mnemonicBackupRequired) {
      return _WalletBackupStatusKind.recoveryPhraseRequired;
    }
    if (hasPasskeyProtection) {
      return _WalletBackupStatusKind.passkeyProtection;
    }
    if (hasEncryptedServerBackup) {
      return _WalletBackupStatusKind.encryptedBackup;
    }
    return _WalletBackupStatusKind.noBackup;
  }

  /// A read-only copy never implies "no backup" when the backup lookup itself
  /// failed: the hint says the status is unknown and can be retried.
  String _withBackupLookupHint(String copy, AppLocalizations l10n) {
    if (encryptedBackupStatusKnown) return copy;
    final separator = copy.endsWith('.') ? ' ' : '. ';
    return '$copy$separator${l10n.walletBackupStatusUnavailableHint}';
  }

  String settingsSummary(
    AppLocalizations l10n, {
    bool linkagePending = false,
  }) {
    switch (_statusKind(linkagePending: linkagePending)) {
      case _WalletBackupStatusKind.loading:
        return l10n.settingsBackupStatusChecking;
      case _WalletBackupStatusKind.noWallet:
        return l10n.settingsBackupStatusNoWallet;
      case _WalletBackupStatusKind.walletless:
        return l10n.settingsBackupStatusWalletless;
      case _WalletBackupStatusKind.encryptedBackupRestoreAvailable:
        return l10n.settingsBackupStatusEncryptedBackupRestoreAvailable;
      case _WalletBackupStatusKind.readOnly:
        return _withBackupLookupHint(
          l10n.settingsBackupStatusReadOnly,
          l10n,
        );
      case _WalletBackupStatusKind.recoveryPhraseRequired:
        return l10n.settingsBackupStatusRecoveryPhraseRequired;
      case _WalletBackupStatusKind.passkeyProtection:
        return l10n.settingsBackupStatusPasskeyProtection;
      case _WalletBackupStatusKind.encryptedBackup:
        return l10n.settingsBackupStatusEncryptedServerBackup;
      case _WalletBackupStatusKind.noBackup:
        return l10n.settingsBackupStatusNoBackup;
    }
  }

  String protectionHeadline(
    AppLocalizations l10n, {
    bool linkagePending = false,
  }) {
    switch (_statusKind(linkagePending: linkagePending)) {
      case _WalletBackupStatusKind.loading:
        return l10n.walletBackupProtectionCheckingHeadline;
      case _WalletBackupStatusKind.noWallet:
        return l10n.walletBackupProtectionNoWalletHeadline;
      case _WalletBackupStatusKind.walletless:
        return l10n.walletBackupProtectionWalletlessHeadline;
      case _WalletBackupStatusKind.encryptedBackupRestoreAvailable:
        return l10n.walletBackupProtectionEncryptedRestoreHeadline;
      case _WalletBackupStatusKind.readOnly:
        return l10n.walletBackupProtectionReadOnlyHeadline;
      case _WalletBackupStatusKind.recoveryPhraseRequired:
        return l10n.walletBackupProtectionRecoveryPhraseHeadline;
      case _WalletBackupStatusKind.passkeyProtection:
        return l10n.walletBackupProtectionPasskeyHeadline;
      case _WalletBackupStatusKind.encryptedBackup:
        return l10n.walletBackupProtectionEncryptedHeadline;
      case _WalletBackupStatusKind.noBackup:
        return l10n.walletBackupProtectionNoBackupHeadline;
    }
  }

  String protectionBody(
    AppLocalizations l10n, {
    bool linkagePending = false,
  }) {
    switch (_statusKind(linkagePending: linkagePending)) {
      case _WalletBackupStatusKind.loading:
        return l10n.walletBackupProtectionCheckingBody;
      case _WalletBackupStatusKind.noWallet:
        return l10n.walletBackupProtectionNoWalletBody;
      case _WalletBackupStatusKind.walletless:
        return l10n.walletBackupProtectionWalletlessBody;
      case _WalletBackupStatusKind.encryptedBackupRestoreAvailable:
        return l10n.walletBackupProtectionEncryptedRestoreBody;
      case _WalletBackupStatusKind.readOnly:
        return _withBackupLookupHint(
          l10n.walletBackupProtectionReadOnlyBody,
          l10n,
        );
      case _WalletBackupStatusKind.recoveryPhraseRequired:
        return l10n.walletBackupProtectionRecoveryPhraseBody;
      case _WalletBackupStatusKind.passkeyProtection:
        return l10n.walletBackupProtectionPasskeyBody;
      case _WalletBackupStatusKind.encryptedBackup:
        return l10n.walletBackupProtectionEncryptedBody;
      case _WalletBackupStatusKind.noBackup:
        return l10n.walletBackupProtectionNoBackupBody;
    }
  }
}

enum _WalletBackupStatusKind {
  loading,
  noWallet,
  walletless,
  encryptedBackupRestoreAvailable,
  readOnly,
  recoveryPhraseRequired,
  passkeyProtection,
  encryptedBackup,
  noBackup,
}

/// The live inputs a backup snapshot is resolved from. A settings screen
/// re-resolves whenever any of them changes, so its row never keeps a "no
/// wallet" claim from before linkage settled, nor an earlier account's copy.
@immutable
class WalletBackupStatusInputs {
  const WalletBackupStatusInputs({
    required this.walletAddress,
    required this.hasWalletIdentity,
    required this.authorityState,
    required this.hasEncryptedBackup,
    required this.hasSigner,
    required this.linkagePending,
    this.profileSignedIn = true,
  });

  /// [profileSignedIn] is the profile account's sign-in state. Only the mobile
  /// row gates on it (a signed-out row is a fixed no-wallet snapshot), so it
  /// passes the value; a screen that does not gate keeps the default.
  factory WalletBackupStatusInputs.of(
    WalletProvider walletProvider, {
    bool profileSignedIn = true,
  }) {
    final authority = walletProvider.authority;
    return WalletBackupStatusInputs(
      walletAddress: walletProvider.currentWalletAddress,
      hasWalletIdentity: walletProvider.hasWalletIdentity,
      authorityState: authority.state,
      hasEncryptedBackup: walletProvider.hasEncryptedWalletBackup,
      hasSigner: walletProvider.hasSigner,
      linkagePending:
          WalletPresentationStateResolver.linkagePendingFor(walletProvider),
      profileSignedIn: profileSignedIn,
    );
  }

  final String? walletAddress;
  final bool hasWalletIdentity;
  final WalletAuthorityState authorityState;
  final bool hasEncryptedBackup;
  final bool hasSigner;
  final bool linkagePending;
  final bool profileSignedIn;

  @override
  bool operator ==(Object other) {
    return other is WalletBackupStatusInputs &&
        other.walletAddress == walletAddress &&
        other.hasWalletIdentity == hasWalletIdentity &&
        other.authorityState == authorityState &&
        other.hasEncryptedBackup == hasEncryptedBackup &&
        other.hasSigner == hasSigner &&
        other.linkagePending == linkagePending &&
        other.profileSignedIn == profileSignedIn;
  }

  @override
  int get hashCode => Object.hash(
        walletAddress,
        hasWalletIdentity,
        authorityState,
        hasEncryptedBackup,
        hasSigner,
        linkagePending,
        profileSignedIn,
      );
}

/// Tracks which inputs the current backup snapshot was resolved for. Only the
/// latest resolve may apply its result; a superseded resolve is dropped.
class WalletBackupStatusTracker {
  WalletBackupStatusInputs? _inputs;
  int _generation = 0;

  /// True when [inputs] differ from the ones the latest resolve started with.
  bool needsResolve(WalletBackupStatusInputs inputs) => inputs != _inputs;

  /// Starts a resolve for [inputs] and returns the token it must present.
  int begin(WalletBackupStatusInputs inputs) {
    _inputs = inputs;
    return ++_generation;
  }

  bool isCurrent(int token) => token == _generation;
}

class WalletBackupStatusResolver {
  static Future<WalletBackupStatusSnapshot> resolve({
    required WalletProvider walletProvider,
    required bool isSignedIn,
    String? walletAddress,
    bool refreshRemote = true,
  }) async {
    final resolvedWallet =
        (walletAddress ?? walletProvider.currentWalletAddress ?? '').trim();
    final hasWalletIdentity =
        resolvedWallet.isNotEmpty || walletProvider.hasWalletIdentity;
    if (!hasWalletIdentity) {
      // While the account's wallet linkage is still settling, absence of a
      // wallet is unknown: stay unresolved rather than claim "no wallet".
      if (WalletPresentationStateResolver.linkagePendingFor(walletProvider)) {
        return const WalletBackupStatusSnapshot.pending();
      }
      // Keep the signed-in state: a signed-in account without a wallet is a
      // walletless account, which must not be read as signed out.
      return WalletBackupStatusSnapshot(
        walletAddress: null,
        isSignedIn: isSignedIn,
        hasWalletIdentity: false,
        hasSigner: false,
        isReadOnlySession: false,
        mnemonicBackupRequired: false,
        hasEncryptedServerBackup: false,
        hasPasskeyProtection: false,
      );
    }

    var mnemonicBackupRequired = false;
    var mnemonicBackupConfirmed = false;
    try {
      mnemonicBackupRequired = await walletProvider.isMnemonicBackupRequired(
        walletAddress: resolvedWallet,
      );
    } catch (_) {
      mnemonicBackupRequired = false;
    }
    try {
      mnemonicBackupConfirmed = await walletProvider.isMnemonicBackupConfirmed(
        walletAddress: resolvedWallet,
      );
    } catch (_) {
      mnemonicBackupConfirmed = false;
    }

    final encryptedBackupEnabled =
        AppConfig.isFeatureEnabled('encryptedWalletBackup');
    final passkeyEnabled =
        kIsWeb && AppConfig.isFeatureEnabled('walletBackupPasskeyWeb');

    var hasEncryptedServerBackup = false;
    var hasPasskeyProtection = false;
    var encryptedBackupStatusKnown = !encryptedBackupEnabled;
    if (encryptedBackupEnabled) {
      try {
        final definition = await walletProvider.getEncryptedWalletBackup(
          walletAddress: resolvedWallet,
          refresh: refreshRemote,
        );
        hasEncryptedServerBackup = definition != null;
        hasPasskeyProtection =
            passkeyEnabled && (definition?.passkeys.isNotEmpty ?? false);
        encryptedBackupStatusKnown = true;
      } catch (_) {
        hasEncryptedServerBackup = false;
        hasPasskeyProtection = false;
        encryptedBackupStatusKnown = false;
      }
    }

    return WalletBackupStatusSnapshot(
      walletAddress: resolvedWallet.isEmpty ? null : resolvedWallet,
      isSignedIn: isSignedIn,
      hasWalletIdentity: hasWalletIdentity,
      hasSigner: walletProvider.hasSigner,
      isReadOnlySession: walletProvider.isReadOnlySession,
      mnemonicBackupRequired: mnemonicBackupRequired,
      mnemonicBackupConfirmed: mnemonicBackupConfirmed,
      hasEncryptedServerBackup: hasEncryptedServerBackup,
      hasPasskeyProtection: hasPasskeyProtection,
      encryptedBackupStatusKnown: encryptedBackupStatusKnown,
    );
  }
}
