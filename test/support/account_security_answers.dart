/// Answers of `GET /api/account/security`, as the server writes them.
Map<String, dynamic> accountSecurityAnswer({
  Map<String, dynamic>? sessions,
  Map<String, dynamic>? signInNotices,
  Map<String, dynamic>? activityRetention,
  Map<String, dynamic>? twoFactor,
  bool? twoFactorCapability,
}) =>
    <String, dynamic>{
      'success': true,
      'data': <String, dynamic>{
        'capabilities': <String, dynamic>{
          'sessionControls': sessions != null,
          'signInNotices': signInNotices != null,
          'activityRetention': activityRetention != null,
          'twoFactor': twoFactorCapability ?? (twoFactor != null),
        },
        if (sessions != null) 'sessions': sessions,
        if (signInNotices != null) 'signInNotices': signInNotices,
        if (activityRetention != null) 'activityRetention': activityRetention,
        if (twoFactor != null) 'twoFactor': twoFactor,
      },
    };

Map<String, dynamic> twoFactorBlock({
  bool enabled = false,
  bool eligible = true,
  String? ineligibleReason,
  String? eligibleAt,
  String? confirmedAt,
  int? resetDelayHours,
  int remaining = 10,
  Map<String, dynamic>? recovery,
  bool authenticatorAvailable = true,
}) =>
    <String, dynamic>{
      'enabled': enabled,
      'eligible': eligible,
      'ineligibleReason': ineligibleReason,
      'eligibleAt': eligibleAt,
      'resetDelayHours': resetDelayHours,
      'confirmedAt': enabled ? confirmedAt ?? '2026-12-01T10:00:00Z' : null,
      'recoveryCodesRemaining': enabled ? remaining : 0,
      'authenticatorAvailable': authenticatorAvailable,
      'recovery': recovery ??
          {'requestedAt': null, 'availableAt': null, 'expiresAt': null},
    };

Map<String, dynamic> sessionsBlock([String lifetime = 'standard']) =>
    <String, dynamic>{
      'lifetime': lifetime,
      'options': <String>['standard', '1d'],
      'pendingLifetime': null,
      'pendingFrom': null,
      'signedOutEverywhereAt': null,
    };

Map<String, dynamic> noticesBlock({
  bool enabled = true,
  bool available = true,
  String? stopsAt,
}) =>
    <String, dynamic>{
      'enabled': enabled,
      'available': available,
      'stopsAt': stopsAt,
    };

Map<String, dynamic> retentionBlock({
  int? days,
  String? effectiveFrom,
  String? lastAppliedAt,
  String? asOf,
}) =>
    <String, dynamic>{
      'days': days,
      'options': <int>[90, 180, 365, 730],
      'effectiveFrom': effectiveFrom,
      'lastAppliedAt': lastAppliedAt,
      'asOf': asOf ?? DateTime.now().toUtc().toIso8601String(),
    };
