import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../../l10n/app_localizations.dart';
import '../../models/account_security.dart';
import '../../services/auth/two_factor_required.dart';
import '../../services/backend_api_service.dart';
import '../../utils/kubus_date_format.dart';
import '../../utils/kubus_family_tokens.dart';
import '../common/kubus_problem_line.dart';
import '../kubus_button.dart';
import 'two_step_messages.dart';

/// Removing two-step sign-in by email, for someone without phone and codes.
/// It stands under the recovery code, which is tried first.
class TwoStepResetSection extends StatefulWidget {
  const TwoStepResetSection({
    super.key,
    this.attempt,
    required this.challenge,
    required this.pending,
    required this.onPending,
    required this.onExpired,
    required this.onBusy,
  });

  final AuthAttempt? attempt;
  final TwoFactorRequiredException challenge;
  final TwoFactorRecovery? pending;
  final ValueChanged<TwoFactorRecovery?> onPending;

  /// The first sign-in step has expired.
  final VoidCallback onExpired;

  /// Back waits while a request is on its way.
  final ValueChanged<bool> onBusy;

  @override
  State<TwoStepResetSection> createState() => _TwoStepResetSectionState();
}

class _TwoStepResetSectionState extends State<TwoStepResetSection> {
  bool _busy = false;
  bool _retry = false;
  String? _message;
  DateTime? _cooldownNoticeAt;
  DateTime? _cooldownUntil;
  Timer? _cooldownTimer;

  bool get _cooldownActive =>
      _cooldownUntil != null && _cooldownUntil!.isAfter(DateTime.now());

  void _setPasswordCooldown(DateTime? eligibleAt) {
    _cooldownTimer?.cancel();
    _cooldownTimer = null;
    _cooldownNoticeAt = eligibleAt?.toLocal();
    final local = _cooldownNoticeAt;
    if (local == null || !local.isAfter(DateTime.now())) {
      _cooldownUntil = null;
      return;
    }
    _cooldownUntil = local;
    _cooldownTimer = Timer(local.difference(DateTime.now()), () {
      if (!mounted) return;
      setState(() {
        _cooldownUntil = null;
        _cooldownTimer = null;
      });
    });
  }

  @override
  void dispose() {
    _cooldownTimer?.cancel();
    super.dispose();
  }

  Future<void> _run(Future<void> Function() step) async {
    final attempt = widget.attempt ?? widget.challenge.attempt ?? AuthAttempt();
    if (!attempt.current) return;
    final route = ModalRoute.of(context)!;
    if (_busy || _cooldownActive) return;
    setState(() {
      _busy = true;
      _message = null;
      _retry = false;
      _cooldownNoticeAt = null;
      _cooldownUntil = null;
      _cooldownTimer?.cancel();
      _cooldownTimer = null;
    });
    widget.onBusy(true);
    try {
      await attempt.run(step, open: () => route.isActive);
    } catch (error) {
      if (!mounted || !attempt.current || !route.isActive) return;
      final cooldown = TwoFactorPasswordCooldown.tryParse(error);
      if (cooldown != null) {
        _setPasswordCooldown(cooldown.eligibleAt);
      } else {
        final code = error is BackendApiRequestException ? error.apiCode : null;
        final failure = TwoFactorFailure.from(error);
        final l = AppLocalizations.of(context)!;
        // 503: the mail is still being sent, or cannot be sent just now.
        final busy = code == 'TWO_FACTOR_UNAVAILABLE';
        if (failure.kind == TwoFactorFailureKind.expired) {
          widget.onExpired();
        }
        final gone = _noLongerWaiting(code, error);
        if (code == 'TWO_FACTOR_RECOVERY_EXPIRED' || gone) {
          widget.onPending(null);
        }
        _retry = busy;
        _message = switch (code) {
          _ when gone => l.twoStepResetGone,
          'TWO_FACTOR_RECOVERY_EXPIRED' => null,
          'TWO_FACTOR_RECOVERY_NOT_READY' => _notReady(l, error),
          'TWO_FACTOR_RECOVERY_LIMIT' => switch (failure.retryAfter) {
              final Duration wait => l.twoStepRecoveryLimitUntil(
                  DateFormat.yMMMd(l.localeName)
                      .add_Hm()
                      .format(DateTime.now().add(wait))),
              null => l.twoStepRecoveryLimit,
            },
          _ => busy ? l.twoStepRecoveryBusy : twoStepFailureMessage(l, failure),
        };
      }
    }
    if (!mounted || !attempt.current || !route.isActive) return;
    setState(() => _busy = false);
    widget.onBusy(false);
  }

  /// Cancelled elsewhere or voided: the server then names no time.
  bool _noLongerWaiting(String? code, Object error) {
    if (code == 'TWO_FACTOR_RECOVERY_NONE') return true;
    if (code != 'TWO_FACTOR_RECOVERY_NOT_READY' ||
        error is! BackendApiRequestException) {
      return false;
    }
    try {
      final body = jsonDecode(error.body ?? '') as Map;
      return body.containsKey('availableAt') && body['availableAt'] == null;
    } catch (_) {
      return false;
    }
  }

  /// The server's date; this device's clock is not asked.
  String? _notReady(AppLocalizations l, Object error) {
    DateTime? from;
    if (error is BackendApiRequestException) {
      try {
        final body = jsonDecode(error.body ?? '');
        from = DateTime.tryParse('${(body as Map)['availableAt']}');
      } catch (_) {}
    }
    from ??= widget.pending?.availableAt;
    return from == null
        ? null
        : l.twoStepRecoveryNotReady(
            DateFormat.yMMMd(l.localeName).add_Hm().format(from.toLocal()));
  }

  Future<void> _start() => _run(() async {
        final pending =
            await BackendApiService().startTwoFactorRecovery(widget.challenge);
        if (mounted && widget.attempt?.current != false) {
          widget.onPending(pending);
        }
      });

  Future<void> _complete() => _run(() async {
        final result = await BackendApiService()
            .completeTwoFactorRecovery(widget.challenge);
        if (mounted && widget.attempt?.current != false) {
          Navigator.of(context).pop(result);
        }
      });

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context)!;
    final type = KubusFamilyType.of(context);
    final cooldownAt = _cooldownNoticeAt;
    final cooldown = cooldownAt == null
        ? null
        : l.securityHubTwoStepPasswordCooldown(
            KubusDateFormat.dateTime(cooldownAt, locale: l.localeName));
    // A waiting request may always be tried: the server decides when.
    final pending = widget.pending;
    final date = DateFormat.yMMMd(l.localeName).add_Hm();
    return Padding(
      padding: const EdgeInsets.only(top: KubusSpace.s34),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Semantics(
              header: true,
              child: Text(l.twoStepRecoveryTitle, style: type.subheading)),
          const SizedBox(height: KubusSpace.s13),
          if (pending == null)
            Text(
                switch (widget.challenge.resetDelayHours) {
                  final int hours => l.twoStepRecoveryBody(hours),
                  null => l.twoStepRecoveryBodyDays,
                },
                style: type.body)
          else ...[
            Semantics(
              liveRegion: true,
              child: Text(
                  l.twoStepRecoveryPending(date.format(pending.availableAt),
                      date.format(pending.expiresAt)),
                  style: type.body),
            ),
            const SizedBox(height: KubusSpace.s8),
            Text(l.twoStepRecoveryHowToCancel, style: type.body),
          ],
          if (cooldown != null) ...[
            const SizedBox(height: KubusSpace.s13),
            Semantics(
              liveRegion: true,
              child: Text(cooldown, style: type.body),
            ),
          ] else if (_message != null) ...[
            const SizedBox(height: KubusSpace.s13),
            KubusProblemLine(_message!),
          ],
          const SizedBox(height: KubusSpace.s21),
          KubusButton(
            form: true,
            variant: KubusButtonVariant.secondary,
            label: _retry
                ? l.commonRetry
                : pending != null
                    ? l.twoStepRecoveryCompleteAction
                    : l.twoStepRecoveryStartAction,
            isFullWidth: true,
            isLoading: _busy,
            onPressed: _cooldownActive
                ? null
                : pending != null
                    ? _complete
                    : _start,
          ),
        ],
      ),
    );
  }
}
