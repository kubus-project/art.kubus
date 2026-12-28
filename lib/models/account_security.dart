enum AccountSessionLifetime { standard, oneDay }

/// What the server has confirmed for one account.
///
/// Each block stands alone: a missing capability or an incomplete block has no
/// value and hides its own row only. Callers must never fill a missing field
/// with a default.
class AccountSecurityModel {
  const AccountSecurityModel({
    this.sessions,
    this.signInNotices,
    this.activityRetention,
    this.twoFactor,
  });

  final AccountTwoFactor? twoFactor;
  final AccountSessionSettings? sessions;
  final AccountSignInNotices? signInNotices;
  final AccountActivityRetention? activityRetention;

  bool get hasSessionControls => sessions != null;

  /// Null when the answer says nothing usable: no envelope, or capabilities
  /// that are advertised and not one of their blocks can be read.
  static AccountSecurityModel? tryParse(Map<String, dynamic> response) {
    if (response['success'] != true) return null;
    final data = response['data'];
    if (data is! Map) return null;
    final capabilities = data['capabilities'];
    if (capabilities is! Map) return const AccountSecurityModel();

    var advertised = false;
    T? block<T>(String capability, String name,
        T? Function(Map<String, dynamic>) parse) {
      if (capabilities[capability] != true) return null;
      advertised = true;
      final raw = data[name];
      return raw is Map ? parse(Map<String, dynamic>.from(raw)) : null;
    }

    final rawTwoFactor = data['twoFactor'];
    final parsedTwoFactor = rawTwoFactor is Map
        ? AccountTwoFactor.tryParse(Map<String, dynamic>.from(rawTwoFactor))
        : null;
    final twoFactorCapability = capabilities['twoFactor'] == true;
    if (twoFactorCapability) advertised = true;

    final model = AccountSecurityModel(
      sessions:
          block('sessionControls', 'sessions', AccountSessionSettings.tryParse),
      signInNotices: block(
          'signInNotices', 'signInNotices', AccountSignInNotices.tryParse),
      activityRetention: block('activityRetention', 'activityRetention',
          AccountActivityRetention.tryParse),
      twoFactor: twoFactorCapability || parsedTwoFactor?.enabled == true
          ? parsedTwoFactor
          : null,
    );
    final empty = model.sessions == null &&
        model.signInNotices == null &&
        model.activityRetention == null &&
        model.twoFactor == null;
    return advertised && empty ? null : model;
  }
}

/// Why two-step sign-in cannot be turned on yet.
enum TwoFactorIneligible { noVerifiedEmail, noPassword, passwordTooNew }

/// A reset by email that is waiting, as the server describes it.
class TwoFactorRecovery {
  const TwoFactorRecovery({
    required this.requestedAt,
    required this.availableAt,
    required this.expiresAt,
  });

  final DateTime requestedAt;
  final DateTime availableAt;
  final DateTime expiresAt;

  /// Null when nothing waits, or the answer is incomplete.
  static TwoFactorRecovery? tryParse(Object? json) {
    if (json is! Map) return null;
    final requestedAt = _parseDate(json['requestedAt']);
    final availableAt = _parseDate(json['availableAt']);
    final expiresAt = _parseDate(json['expiresAt']);
    if (requestedAt == null || availableAt == null || expiresAt == null) {
      return null;
    }
    return TwoFactorRecovery(
      requestedAt: requestedAt,
      availableAt: availableAt,
      expiresAt: expiresAt,
    );
  }
}

/// Two-step sign-in of this account.
class AccountTwoFactor {
  const AccountTwoFactor({
    required this.enabled,
    required this.eligible,
    this.ineligible,
    this.eligibleAt,
    this.resetDelayHours,
    this.confirmedAt,
    this.recoveryCodesRemaining,
    this.recovery,
    this.authenticatorAvailable = true,
  });

  final bool enabled;
  final bool? eligible;

  /// False while the server cannot check codes from an authenticator.
  final bool authenticatorAvailable;
  final TwoFactorIneligible? ineligible;
  final DateTime? eligibleAt;
  final int? resetDelayHours;
  final DateTime? confirmedAt;
  final int? recoveryCodesRemaining;
  final TwoFactorRecovery? recovery;

  static AccountTwoFactor? tryParse(Map<String, dynamic> json) {
    final enabled = json['enabled'];
    final eligible = json['eligible'];
    if (enabled is! bool ||
        eligible != null && eligible is! bool ||
        !enabled && eligible == null) {
      return null;
    }
    final remaining = json['recoveryCodesRemaining'];
    final resetDelayHours = json['resetDelayHours'];
    return AccountTwoFactor(
      enabled: enabled,
      eligible: eligible as bool?,
      ineligible: switch (json['ineligibleReason']) {
        'no_verified_email' => TwoFactorIneligible.noVerifiedEmail,
        'no_password' => TwoFactorIneligible.noPassword,
        'password_too_new' => TwoFactorIneligible.passwordTooNew,
        _ => null,
      },
      eligibleAt: _parseDate(json['eligibleAt']),
      resetDelayHours: resetDelayHours is int && resetDelayHours > 0
          ? resetDelayHours
          : null,
      confirmedAt: _parseDate(json['confirmedAt']),
      recoveryCodesRemaining: remaining is num ? remaining.toInt() : null,
      recovery: TwoFactorRecovery.tryParse(json['recovery']),
      authenticatorAvailable: json['authenticatorAvailable'] != false,
    );
  }
}

/// The emails about a sign-in from a new device.
class AccountSignInNotices {
  const AccountSignInNotices({
    required this.enabled,
    required this.available,
    required this.stopsAt,
  });

  /// The person's own choice.
  final bool enabled;

  /// False for an account without a confirmed email: nothing can be sent.
  final bool available;

  /// Set by the server while a switch-off still waits.
  final DateTime? stopsAt;

  static AccountSignInNotices? tryParse(Map<String, dynamic> json) {
    final enabled = json['enabled'];
    final available = json['available'];
    final stopsAt = _parseDate(json['stopsAt']);
    if (enabled is! bool ||
        available is! bool ||
        !json.containsKey('stopsAt') ||
        (json['stopsAt'] != null && stopsAt == null)) {
      return null;
    }
    return AccountSignInNotices(
        enabled: enabled, available: available, stopsAt: stopsAt);
  }
}

/// How long the server keeps this account's activity history.
class AccountActivityRetention {
  const AccountActivityRetention({
    required this.days,
    required this.effectiveFrom,
    required this.lastAppliedAt,
    this.asOf,
  });

  static const List<int> options = <int>[730, 365, 180, 90];

  /// Null keeps everything until the account is deleted.
  final int? days;

  /// Set by the server while the choice still waits.
  final DateTime? effectiveFrom;
  final DateTime? lastAppliedAt;

  /// The server's time of this answer. What this device deletes is counted from
  /// it, never from the device clock; without it nothing is deleted.
  final DateTime? asOf;

  static AccountActivityRetention? tryParse(Map<String, dynamic> json) {
    final days = json['days'];
    final offered = json['options'];
    final effectiveFrom = _parseDate(json['effectiveFrom']);
    final lastAppliedAt = _parseDate(json['lastAppliedAt']);
    if (!json.containsKey('days') ||
        !json.containsKey('effectiveFrom') ||
        !json.containsKey('lastAppliedAt') ||
        (days != null && !options.contains(days)) ||
        offered is! List ||
        !options.every(offered.contains) ||
        (json['effectiveFrom'] != null && effectiveFrom == null) ||
        (json['lastAppliedAt'] != null && lastAppliedAt == null)) {
      return null;
    }
    return AccountActivityRetention(
      days: days as int?,
      effectiveFrom: effectiveFrom,
      lastAppliedAt: lastAppliedAt,
      asOf: _parseDate(json['asOf']),
    );
  }
}

DateTime? _parseDate(dynamic value) {
  if (value is! String || value.trim().isEmpty) return null;
  return DateTime.tryParse(value)?.toLocal();
}

class AccountSessionSettings {
  const AccountSessionSettings({
    required this.lifetime,
    required this.pendingLifetime,
    required this.pendingFrom,
    required this.signedOutEverywhereAt,
  });

  final AccountSessionLifetime lifetime;
  final AccountSessionLifetime? pendingLifetime;
  final DateTime? pendingFrom;
  final DateTime? signedOutEverywhereAt;

  /// Standard has been chosen and waits. The server says so by its own clock;
  /// this device's clock is not asked. The page rereads when it opens.
  bool get standardIsPending =>
      pendingLifetime == AccountSessionLifetime.standard;

  static AccountSessionSettings? tryParse(Map<String, dynamic> json) {
    if (!json.containsKey('options') ||
        !json.containsKey('pendingLifetime') ||
        !json.containsKey('pendingFrom') ||
        !json.containsKey('signedOutEverywhereAt')) {
      return null;
    }

    final lifetime = _parseLifetime(json['lifetime']);
    final options = json['options'];
    if (lifetime == null ||
        options is! List ||
        !options.contains('standard') ||
        !options.contains('1d')) {
      return null;
    }

    final pendingLifetime = json['pendingLifetime'] == null
        ? null
        : _parseLifetime(json['pendingLifetime']);
    if (json['pendingLifetime'] != null &&
        pendingLifetime != AccountSessionLifetime.standard) {
      return null;
    }

    final pendingFrom = _parseDate(json['pendingFrom']);
    if ((json['pendingFrom'] != null && pendingFrom == null) ||
        (pendingLifetime == null) != (pendingFrom == null) ||
        (pendingLifetime != null &&
            lifetime != AccountSessionLifetime.oneDay)) {
      return null;
    }
    final signedOutAt = _parseDate(json['signedOutEverywhereAt']);
    if (json['signedOutEverywhereAt'] != null && signedOutAt == null) {
      return null;
    }

    return AccountSessionSettings(
      lifetime: lifetime,
      pendingLifetime: pendingLifetime,
      pendingFrom: pendingFrom,
      signedOutEverywhereAt: signedOutAt,
    );
  }

  static AccountSessionLifetime? _parseLifetime(dynamic value) =>
      switch (value) {
        'standard' => AccountSessionLifetime.standard,
        '1d' => AccountSessionLifetime.oneDay,
        _ => null,
      };
}
