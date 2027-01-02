import 'dart:convert';

import 'package:flutter/foundation.dart';

import '../features/web3/web3_entry_gate.dart';

/// Identity-dependent action a visitor attempted before having an account.
///
/// Only non-sensitive engagement and entry-point actions are representable
/// here. Server mutations are re-confirmed after authentication; entry-point
/// actions restore their form without replaying a server mutation.
enum PendingActionType {
  save,
  like,
  follow,
  comment,
  contribute,
  claimInstitution,
  claimMarker,
  addMarker,
  // Support Center submissions remain payload-free. Comment text and its
  // optional reply target travel with the kept comment action itself.
  supportContact,
  supportBug,
  supportReply;

  String get storageValue => name;

  /// Entry continuations that must remain available until their page takes
  /// and opens the requested form.
  bool get opensFormAfterConfirmation => switch (this) {
        PendingActionType.claimInstitution ||
        PendingActionType.claimMarker ||
        PendingActionType.addMarker =>
          true,
        PendingActionType.save ||
        PendingActionType.like ||
        PendingActionType.follow ||
        PendingActionType.comment ||
        PendingActionType.contribute ||
        PendingActionType.supportContact ||
        PendingActionType.supportBug ||
        PendingActionType.supportReply =>
          false,
      };

  /// Entry-point continuations must not be resumed by two tabs at once.
  /// Save, like and follow set an explicit server state and are safe to repeat.
  bool get requiresCrossTabClaim => switch (this) {
        PendingActionType.save ||
        PendingActionType.like ||
        PendingActionType.follow =>
          false,
        PendingActionType.comment ||
        PendingActionType.contribute ||
        PendingActionType.claimInstitution ||
        PendingActionType.claimMarker ||
        PendingActionType.addMarker ||
        PendingActionType.supportContact ||
        PendingActionType.supportBug ||
        PendingActionType.supportReply =>
          true
      };

  static PendingActionType? fromStorage(String? value) {
    final normalized = (value ?? '').trim();
    for (final type in PendingActionType.values) {
      if (type.storageValue == normalized) return type;
    }
    return null;
  }
}

/// Entity the pending action applies to.
enum PendingActionTargetType {
  artwork,
  event,
  exhibition,
  collection,
  institution,
  post,
  user,
  marker,
  supportRequest;

  String get storageValue => name;

  static PendingActionTargetType? fromStorage(String? value) {
    final normalized = (value ?? '').trim();
    for (final type in PendingActionTargetType.values) {
      if (type.storageValue == normalized) return type;
    }
    return null;
  }
}

/// Durable page-facing state of a kept action. `none` is returned by the
/// provider when there is no intent; the remaining values belong to the saved
/// intent itself.
enum PendingActionStatus {
  none,
  captured,
  waitingForEmail,
  entryRestored,
  done,
  failed;

  String get storageValue => name;

  static PendingActionStatus? fromStorage(String? value) {
    final normalized = (value ?? '').trim();
    for (final status in PendingActionStatus.values) {
      if (status != PendingActionStatus.none &&
          status.storageValue == normalized) {
        return status;
      }
    }
    return null;
  }
}

/// Serialisable record of "what the visitor was trying to do" when the app
/// asked them to create an account.
///
/// Deliberately minimal: identifiers, an in-app return route, and short public
/// institution display details. It never stores credentials, tokens, wallet
/// material, precise location history or executable callbacks, and it can
/// never widen server-side authorization — the backend re-checks the target
/// and the caller on replay.
@immutable
class PendingActionIntent {
  const PendingActionIntent({
    required this.actionType,
    required this.targetType,
    required this.targetId,
    required this.returnRoute,
    required this.sourceScreen,
    required this.createdAtUtc,
    this.accountBoundAtUtc,
    this.targetLabel,
    this.targetSubtitle,
    this.targetImageUrl,
    this.markerId,
    this.sessionId,
    this.capturedByUserId,
    this.status = PendingActionStatus.captured,
    this.failureStage,
    this.returnArguments = const <String, String>{},
    this.draftText,
    this.replyToCommentId,
    this.replyToAuthorName,
  });

  static const int _maxIdLength = 128;
  static const int _maxLabelLength = 120;
  static const int _maxRouteLength = 160;
  static const int _maxArgumentEntries = 6;
  static const int _maxImageUrlLength = 512;
  static const Duration ttl = Duration(hours: 24);
  static const Duration accountTtl = Duration(days: 30);

  final PendingActionType actionType;
  final PendingActionTargetType targetType;

  /// Stable backend identifier of the target entity.
  final String targetId;

  /// Human-readable target name, used only to render confirmation copy.
  final String? targetLabel;

  /// Optional public place line retained for an institution save continuation.
  final String? targetSubtitle;

  /// Optional public image reference retained for an institution save
  /// continuation. Query strings and fragments are stripped before storage.
  final String? targetImageUrl;

  /// Canonical in-app route to return to. Always a local absolute path.
  final String returnRoute;

  /// String-only route arguments needed to rebuild [returnRoute].
  final Map<String, String> returnArguments;

  /// Screen the action was attempted from (telemetry dimension).
  final String sourceScreen;

  /// Optional map marker to reopen so the visitor lands back on the exact
  /// overlay they were looking at.
  final String? markerId;

  /// Telemetry session that captured the intent, so the guest session and the
  /// authenticated session stay correlatable.
  final String? sessionId;

  /// Account that captured the intent, or null when a guest captured it.
  ///
  /// A guest intent is meant to be completed by whichever account the visitor
  /// then creates. An intent captured *while signed in* belongs to that
  /// account only, and must not be offered to a different one after a sign-out
  /// and sign-in on the same device.
  final String? capturedByUserId;

  /// Stored state lets the action-result page survive reloads and email links.
  final PendingActionStatus status;

  /// Coarse failure category only. Exception text is never persisted or shown.
  final String? failureStage;

  /// Words and reply context retained with a pending comment until it is sent.
  final String? draftText;
  final String? replyToCommentId;
  final String? replyToAuthorName;

  /// Stable localization key for the plain sentence belonging to this action.
  /// The page resolves this key in the current locale and must not show a raw
  /// backend or exception message.
  String? get failureMessageId {
    if (status != PendingActionStatus.failed) return null;
    return switch (actionType) {
      PendingActionType.save => 'pendingActionSaveFailed',
      PendingActionType.like => 'pendingActionLikeFailed',
      PendingActionType.follow => 'pendingActionFollowFailed',
      PendingActionType.comment => 'pendingActionCommentFailed',
      PendingActionType.contribute => 'pendingActionContributeFailed',
      PendingActionType.claimInstitution =>
        'pendingActionClaimInstitutionFailed',
      PendingActionType.claimMarker => 'pendingActionClaimMarkerFailed',
      PendingActionType.addMarker => 'pendingActionAddMarkerFailed',
      PendingActionType.supportContact => 'pendingActionSupportContactFailed',
      PendingActionType.supportBug => 'pendingActionSupportBugFailed',
      PendingActionType.supportReply => 'pendingActionSupportReplyFailed',
    };
  }

  /// True when [actorUserId] may act on this intent.
  bool isClaimableBy(String? actorUserId) {
    final owner = (capturedByUserId ?? '').trim();
    if (owner.isEmpty) return true;
    return owner == (actorUserId ?? '').trim();
  }

  final DateTime createdAtUtc;

  /// When a guest's action became pinned to a newly-created account. The
  /// account's 30-day window begins here; older records without this value use
  /// [createdAtUtc].
  final DateTime? accountBoundAtUtc;

  bool isExpiredAt(DateTime nowUtc) {
    final owner = (capturedByUserId ?? '').trim();
    final isAccountBound = owner.isNotEmpty;
    final anchor = isAccountBound
        ? (accountBoundAtUtc ?? createdAtUtc).toUtc()
        : createdAtUtc.toUtc();
    final lifetime = isAccountBound ? accountTtl : ttl;
    return nowUtc.toUtc().difference(anchor) >= lifetime;
  }

  bool get isValid => targetId.isNotEmpty && isSafeInternalRoute(returnRoute);

  /// Whether [other] is this same press: target, moment and who made it.
  bool isSameCapture(PendingActionIntent? other) =>
      other != null &&
      other.identityKey == identityKey &&
      other.createdAtUtc.toUtc() == createdAtUtc.toUtc() &&
      (other.capturedByUserId ?? '').trim() == (capturedByUserId ?? '').trim();

  /// Stable key used for exactly-once bookkeeping.
  String get identityKey =>
      '${actionType.storageValue}:${targetType.storageValue}:$targetId';

  /// Rejects anything that could turn into an open redirect.
  ///
  /// A plain "starts with `/`, no `//`, no `\`" check is not enough. Browsers
  /// strip TAB/LF/CR from URLs, so `/<TAB>/evil.example` becomes protocol
  /// relative; and percent-encoding hides both the separators and `..` from a
  /// literal `contains` check. This therefore rejects control characters
  /// outright and re-checks the decoded form.
  static bool isSafeInternalRoute(String? route) {
    final value = (route ?? '').trim();
    if (value.isEmpty || value.length > _maxRouteLength) return false;
    if (!value.startsWith('/')) return false;

    // Characters a browser or URL parser may strip or treat as a line break.
    for (final unit in value.codeUnits) {
      if (unit < 0x20 || unit == 0x7F || unit == 0x85 || unit == 0xFEFF) {
        return false;
      }
    }

    // Check the raw form and the decoded form, so %2F%2F, %5C and %2e%2e
    // cannot slip past the literal checks below.
    String decoded;
    try {
      decoded = Uri.decodeFull(value);
    } catch (_) {
      return false;
    }

    for (final candidate in <String>[value, decoded]) {
      if (candidate.startsWith('//')) return false;
      if (candidate.contains('\\')) return false;
      if (candidate.contains('..')) return false;
      if (!candidate.startsWith('/')) return false;
    }

    final parsed = Uri.tryParse(value);
    if (parsed == null) return false;
    if (parsed.hasScheme || parsed.hasAuthority) return false;
    if (!Web3EntryGate.canOpenRoute(parsed.path)) return false;
    // A colon in the first segment is read as a scheme by some parsers.
    final firstSegment = value.substring(1).split('/').first;
    if (firstSegment.contains(':')) return false;
    return true;
  }

  static String _pathOnly(String route) {
    final queryAt = route.indexOf('?');
    final fragmentAt = route.indexOf('#');
    var end = route.length;
    if (queryAt >= 0) end = queryAt;
    if (fragmentAt >= 0 && fragmentAt < end) end = fragmentAt;
    return route.substring(0, end);
  }

  static String _clip(String value, int maxLength) {
    final trimmed = value.trim();
    return trimmed.length > maxLength
        ? trimmed.substring(0, maxLength)
        : trimmed;
  }

  static Map<String, String> _sanitizeArguments(Object? raw) {
    if (raw is! Map) return const <String, String>{};
    final out = <String, String>{};
    for (final entry in raw.entries) {
      if (out.length >= _maxArgumentEntries) break;
      final key = entry.key.toString().trim();
      if (key.isEmpty || key.length > 32) continue;
      final value = entry.value;
      if (value == null) continue;
      final stringValue = _clip(value.toString(), _maxIdLength);
      if (stringValue.isEmpty) continue;
      out[key] = stringValue;
    }
    return Map<String, String>.unmodifiable(out);
  }

  /// Sanitizes route arguments used across an auth/onboarding round trip.
  /// The same narrow string-only contract as pending actions prevents auth
  /// callbacks and deep links from carrying executable or sensitive objects.
  static Map<String, String> sanitizeReturnArguments(Object? raw) =>
      _sanitizeArguments(raw);

  PendingActionIntent copyWith({
    String? sessionId,
    String? capturedByUserId,
    DateTime? accountBoundAtUtc,
    PendingActionStatus? status,
    String? failureStage,
    bool clearFailureStage = false,
    String? draftText,
    String? replyToCommentId,
    String? replyToAuthorName,
    bool replaceReplyTarget = false,
    bool clearCommentDraft = false,
  }) {
    final previousOwner = (this.capturedByUserId ?? '').trim();
    final nextOwner = (capturedByUserId ?? this.capturedByUserId ?? '').trim();
    final ownerWasAdded = previousOwner.isEmpty && nextOwner.isNotEmpty;
    final nextStatus = status ?? this.status;
    final keepCommentDraft = actionType == PendingActionType.comment &&
        nextStatus != PendingActionStatus.done &&
        !clearCommentDraft;
    return PendingActionIntent(
      actionType: actionType,
      targetType: targetType,
      targetId: targetId,
      targetLabel: targetLabel,
      targetSubtitle: targetSubtitle,
      targetImageUrl: targetImageUrl,
      returnRoute: returnRoute,
      returnArguments: returnArguments,
      sourceScreen: sourceScreen,
      markerId: markerId,
      sessionId: sessionId ?? this.sessionId,
      capturedByUserId: capturedByUserId ?? this.capturedByUserId,
      accountBoundAtUtc: accountBoundAtUtc ??
          this.accountBoundAtUtc ??
          (ownerWasAdded ? DateTime.now().toUtc() : null),
      status: nextStatus,
      failureStage:
          clearFailureStage ? null : failureStage ?? this.failureStage,
      createdAtUtc: createdAtUtc,
      draftText:
          keepCommentDraft ? (draftText ?? this.draftText ?? '').trim() : null,
      replyToCommentId: keepCommentDraft
          ? _clip(
              replaceReplyTarget
                  ? replyToCommentId ?? ''
                  : replyToCommentId ?? this.replyToCommentId ?? '',
              _maxIdLength,
            )
          : null,
      replyToAuthorName: keepCommentDraft
          ? _clip(
              replaceReplyTarget
                  ? replyToAuthorName ?? ''
                  : replyToAuthorName ?? this.replyToAuthorName ?? '',
              _maxLabelLength,
            )
          : null,
    );
  }

  Map<String, Object?> toJson() => <String, Object?>{
        'action_type': actionType.storageValue,
        'target_type': targetType.storageValue,
        'target_id': targetId,
        if (targetLabel != null && targetLabel!.isNotEmpty)
          'target_label': targetLabel,
        if (targetSubtitle != null && targetSubtitle!.isNotEmpty)
          'target_subtitle': targetSubtitle,
        if (targetImageUrl != null && targetImageUrl!.isNotEmpty)
          'target_image_url': targetImageUrl,
        'return_route': returnRoute,
        if (returnArguments.isNotEmpty) 'return_arguments': returnArguments,
        'source_screen': sourceScreen,
        if (markerId != null && markerId!.isNotEmpty) 'marker_id': markerId,
        if (sessionId != null && sessionId!.isNotEmpty) 'session_id': sessionId,
        if (capturedByUserId != null && capturedByUserId!.isNotEmpty)
          'captured_by_user_id': capturedByUserId,
        'status': status.storageValue,
        if (accountBoundAtUtc != null)
          'account_bound_at': accountBoundAtUtc!.toUtc().toIso8601String(),
        if (failureStage != null && failureStage!.isNotEmpty)
          'failure_stage': failureStage,
        if (actionType == PendingActionType.comment &&
            status != PendingActionStatus.done &&
            (draftText ?? '').trim().isNotEmpty)
          'draft_text': draftText!.trim(),
        if (actionType == PendingActionType.comment &&
            status != PendingActionStatus.done &&
            (replyToCommentId ?? '').trim().isNotEmpty)
          'reply_to_comment_id': _clip(replyToCommentId!, _maxIdLength),
        if (actionType == PendingActionType.comment &&
            status != PendingActionStatus.done &&
            (replyToAuthorName ?? '').trim().isNotEmpty)
          'reply_to_author_name': _clip(replyToAuthorName!, _maxLabelLength),
        'created_at': createdAtUtc.toUtc().toIso8601String(),
      };

  String encode() => jsonEncode(toJson());

  /// Rebuilds an intent from storage. Returns null for anything malformed,
  /// unknown or unsafe so a corrupted preference can never drive navigation.
  static PendingActionIntent? fromJson(Map<String, Object?> json) {
    final actionType = PendingActionType.fromStorage(
      json['action_type']?.toString(),
    );
    final targetType = PendingActionTargetType.fromStorage(
      json['target_type']?.toString(),
    );
    if (actionType == null || targetType == null) return null;

    final targetId = _clip((json['target_id'] ?? '').toString(), _maxIdLength);
    if (targetId.isEmpty) return null;

    final returnRoute = (json['return_route'] ?? '').toString().trim();
    if (!isSafeInternalRoute(returnRoute)) return null;

    final createdAt = DateTime.tryParse((json['created_at'] ?? '').toString());
    if (createdAt == null) return null;
    final accountBoundAt =
        DateTime.tryParse((json['account_bound_at'] ?? '').toString());

    final label = _clip(
      (json['target_label'] ?? '').toString(),
      _maxLabelLength,
    );
    final subtitle = _clip(
      (json['target_subtitle'] ?? '').toString(),
      _maxLabelLength,
    );
    final imageUrl = _sanitizePublicImageReference(
      json['target_image_url']?.toString(),
    );
    final marker = _clip((json['marker_id'] ?? '').toString(), _maxIdLength);
    final session = _clip((json['session_id'] ?? '').toString(), _maxIdLength);
    final owner = _clip(
      (json['captured_by_user_id'] ?? '').toString(),
      _maxIdLength,
    );
    final sourceScreen = _clip(
      (json['source_screen'] ?? '').toString(),
      _maxLabelLength,
    );
    final status =
        PendingActionStatus.fromStorage(json['status']?.toString()) ??
            PendingActionStatus.captured;
    final failureStage = _clip(
      (json['failure_stage'] ?? '').toString(),
      48,
    );
    final commentDraftAllowed = actionType == PendingActionType.comment &&
        status != PendingActionStatus.done;
    final draftText =
        commentDraftAllowed ? (json['draft_text'] ?? '').toString().trim() : '';
    final replyToCommentId = commentDraftAllowed
        ? _clip((json['reply_to_comment_id'] ?? '').toString(), _maxIdLength)
        : '';
    final replyToAuthorName = commentDraftAllowed
        ? _clip(
            (json['reply_to_author_name'] ?? '').toString(), _maxLabelLength)
        : '';

    return PendingActionIntent(
      actionType: actionType,
      targetType: targetType,
      targetId: targetId,
      targetLabel: label.isEmpty ? null : label,
      targetSubtitle: subtitle.isEmpty ? null : subtitle,
      targetImageUrl: imageUrl,
      returnRoute: returnRoute,
      returnArguments: _sanitizeArguments(json['return_arguments']),
      sourceScreen: sourceScreen.isEmpty ? 'unknown' : sourceScreen,
      markerId: marker.isEmpty ? null : marker,
      sessionId: session.isEmpty ? null : session,
      capturedByUserId: owner.isEmpty ? null : owner,
      accountBoundAtUtc: accountBoundAt?.toUtc(),
      status: status,
      failureStage: failureStage.isEmpty ? null : failureStage,
      createdAtUtc: createdAt.toUtc(),
      draftText: draftText.isEmpty ? null : draftText,
      replyToCommentId: replyToCommentId.isEmpty ? null : replyToCommentId,
      replyToAuthorName: replyToAuthorName.isEmpty ? null : replyToAuthorName,
    );
  }

  static PendingActionIntent? decode(String? raw) {
    final value = (raw ?? '').trim();
    if (value.isEmpty) return null;
    try {
      final decoded = jsonDecode(value);
      if (decoded is! Map) return null;
      return fromJson(decoded.map((k, v) => MapEntry(k.toString(), v)));
    } catch (_) {
      return null;
    }
  }

  /// Builds a sanitised intent from call sites. Returns null when the caller
  /// supplied an unusable target or an unsafe route.
  static PendingActionIntent? create({
    required PendingActionType actionType,
    required PendingActionTargetType targetType,
    required String targetId,
    required String returnRoute,
    required String sourceScreen,
    String? targetLabel,
    String? targetSubtitle,
    String? targetImageUrl,
    String? markerId,
    String? draftText,
    String? replyToCommentId,
    String? replyToAuthorName,
    String? sessionId,
    Map<String, String> returnArguments = const <String, String>{},
    DateTime? nowUtc,
  }) {
    final id = _clip(targetId, _maxIdLength);
    if (id.isEmpty) return null;
    // Some return routes are derived from the browser URL the visitor arrived
    // on, so their query and fragment are attacker-influenceable. The path is
    // all that is needed to get back to the entity; persisting the rest would
    // re-apply a stranger's parameters to the address bar after signup.
    final route = _pathOnly(returnRoute.trim());
    if (!isSafeInternalRoute(route)) return null;

    final label = _clip(targetLabel ?? '', _maxLabelLength);
    final subtitle = _clip(targetSubtitle ?? '', _maxLabelLength);
    final imageUrl = _sanitizePublicImageReference(targetImageUrl);
    final marker = _clip(markerId ?? '', _maxIdLength);
    final session = _clip(sessionId ?? '', _maxIdLength);
    final commentDraftAllowed = actionType == PendingActionType.comment;
    final keptDraft = commentDraftAllowed ? (draftText ?? '').trim() : '';
    final clippedReplyId =
        commentDraftAllowed ? _clip(replyToCommentId ?? '', _maxIdLength) : '';
    final clippedReplyName = commentDraftAllowed
        ? _clip(replyToAuthorName ?? '', _maxLabelLength)
        : '';

    return PendingActionIntent(
      actionType: actionType,
      targetType: targetType,
      targetId: id,
      targetLabel: label.isEmpty ? null : label,
      targetSubtitle: subtitle.isEmpty ? null : subtitle,
      targetImageUrl: imageUrl,
      returnRoute: route,
      returnArguments: _sanitizeArguments(returnArguments),
      sourceScreen: _clip(sourceScreen, _maxLabelLength).isEmpty
          ? 'unknown'
          : _clip(sourceScreen, _maxLabelLength),
      markerId: marker.isEmpty ? null : marker,
      sessionId: session.isEmpty ? null : session,
      createdAtUtc: (nowUtc ?? DateTime.now()).toUtc(),
      draftText: keptDraft.isEmpty ? null : keptDraft,
      replyToCommentId: clippedReplyId.isEmpty ? null : clippedReplyId,
      replyToAuthorName: clippedReplyName.isEmpty ? null : clippedReplyName,
    );
  }

  static String? _sanitizePublicImageReference(String? value) {
    final clipped = _clip(value ?? '', _maxImageUrlLength);
    if (clipped.isEmpty) return null;
    final parsed = Uri.tryParse(clipped);
    if (parsed == null ||
        parsed.userInfo.isNotEmpty ||
        (parsed.hasScheme &&
            parsed.scheme != 'http' &&
            parsed.scheme != 'https')) {
      return null;
    }
    var end = clipped.length;
    for (final delimiter in <String>['?', '#']) {
      final index = clipped.indexOf(delimiter);
      if (index >= 0 && index < end) end = index;
    }
    final sanitized = clipped.substring(0, end).trim();
    return sanitized.isEmpty ? null : sanitized;
  }

  @override
  bool operator ==(Object other) =>
      other is PendingActionIntent &&
      other.actionType == actionType &&
      other.targetType == targetType &&
      other.targetId == targetId &&
      other.returnRoute == returnRoute &&
      other.markerId == markerId &&
      other.createdAtUtc.toUtc() == createdAtUtc.toUtc();

  @override
  int get hashCode => Object.hash(
        actionType,
        targetType,
        targetId,
        returnRoute,
        markerId,
        createdAtUtc.toUtc(),
      );
}
