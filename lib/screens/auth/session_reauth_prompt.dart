import 'package:flutter/material.dart';
import '../../widgets/inline_loading.dart';

import '../../services/pin_hashing.dart';
import '../../providers/wallet_provider.dart';
import '../../utils/kubus_family_tokens.dart';
import '../../widgets/common/kubus_flat_link.dart';
import '../../widgets/common/kubus_problem_line.dart';
import '../../widgets/forms/kubus_form.dart';
import '../../widgets/kubus_button.dart';

enum SessionReauthDecision {
  verified,
  signIn,
  cancelled,
}

class SessionReauthPrompt extends StatefulWidget {
  const SessionReauthPrompt({
    super.key,
    required this.title,
    required this.message,
    required this.showBiometrics,
    required this.showPin,
    required this.onBiometric,
    required this.onVerifyPin,
    required this.getPinLockoutSeconds,
    required this.biometricButtonLabel,
    required this.pinLabel,
    required this.pinSubmitLabel,
    required this.cancelLabel,
    required this.signInLabel,
    required this.pinIncorrectMessage,
    required this.pinLockedMessage,
    required this.biometricUnavailableMessage,
    required this.biometricFailedMessage,
  });

  final String title;
  final String message;

  final bool showBiometrics;
  final bool showPin;

  final Future<BiometricAuthOutcome> Function() onBiometric;
  final Future<PinVerifyResult> Function(String pin) onVerifyPin;
  final Future<int> Function() getPinLockoutSeconds;

  final String biometricButtonLabel;
  final String pinLabel;
  final String pinSubmitLabel;
  final String cancelLabel;
  final String signInLabel;

  final String pinIncorrectMessage;
  final String Function(int seconds) pinLockedMessage;
  final String biometricUnavailableMessage;
  final String biometricFailedMessage;

  @override
  State<SessionReauthPrompt> createState() => _SessionReauthPromptState();
}

class _SessionReauthPromptState extends State<SessionReauthPrompt> {
  final TextEditingController _pinController = TextEditingController();
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    _pinController.dispose();
    super.dispose();
  }

  Future<void> _runWithBusy(Future<void> Function() action) async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await action();
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _handleBiometric() async {
    await _runWithBusy(() async {
      final outcome = await widget.onBiometric();
      if (!mounted) return;
      if (outcome == BiometricAuthOutcome.success) {
        Navigator.of(context).pop(SessionReauthDecision.verified);
        return;
      }
      if (outcome == BiometricAuthOutcome.cancelled) {
        return;
      }
      if (outcome == BiometricAuthOutcome.notAvailable) {
        setState(() => _error = widget.biometricUnavailableMessage);
        return;
      }
      setState(() => _error = widget.biometricFailedMessage);
    });
  }

  Future<void> _handlePin() async {
    final pin = _pinController.text.trim();
    if (pin.isEmpty) return;

    await _runWithBusy(() async {
      final remaining = await widget.getPinLockoutSeconds();
      if (!mounted) return;
      if (remaining > 0) {
        setState(() => _error = widget.pinLockedMessage(remaining));
        return;
      }

      final result = await widget.onVerifyPin(pin);
      if (!mounted) return;
      if (result.isSuccess) {
        Navigator.of(context).pop(SessionReauthDecision.verified);
        return;
      }

      if (result.outcome == PinVerifyOutcome.lockedOut) {
        final seconds = result.remainingLockoutSeconds;
        setState(() => _error = widget.pinLockedMessage(seconds));
        return;
      }

      setState(() => _error = widget.pinIncorrectMessage);
    });
  }

  @override
  Widget build(BuildContext context) {
    final colors = KubusFamilyColors.of(context);
    final type = KubusFamilyType.of(context);
    final showSignInFallback = !widget.showBiometrics && !widget.showPin;

    return Material(
      color: colors.ground,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 520),
        child: Padding(
          padding: const EdgeInsets.all(KubusSpace.s21),
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(widget.title, style: type.heading),
                const SizedBox(height: KubusSpace.s13),
                Text(widget.message, style: type.body),
                if (_error != null) ...[
                  const SizedBox(height: KubusSpace.s13),
                  KubusProblemLine(
                    _error!,
                    key: const Key('reauth_error'),
                  ),
                ],
                const SizedBox(height: KubusSpace.s21),
                if (widget.showBiometrics) ...[
                  Row(
                    children: [
                      Expanded(
                        child: Align(
                          alignment: AlignmentDirectional.centerStart,
                          child: KubusFlatLink(
                            key: const Key('reauth_biometric_button'),
                            label: widget.biometricButtonLabel,
                            onPressed: _busy ? null : _handleBiometric,
                          ),
                        ),
                      ),
                      if (_busy)
                        const SizedBox(
                          width: 18,
                          height: 18,
                          child: InlineLoading(tileSize: 4),
                        ),
                    ],
                  ),
                  const SizedBox(height: KubusSpace.s13),
                ],
                if (widget.showPin) ...[
                  Text(widget.pinLabel, style: type.smallStrong),
                  const SizedBox(height: KubusSpace.s8),
                  TextField(
                    key: const Key('reauth_pin_input'),
                    controller: _pinController,
                    keyboardType: TextInputType.number,
                    obscureText: true,
                    enabled: !_busy,
                    style: kubusFlatFieldTextStyle(context),
                    decoration: kubusFlatFieldDecoration(
                      context,
                    ),
                    onSubmitted: (_) => _handlePin(),
                  ),
                  const SizedBox(height: KubusSpace.s13),
                  KubusButton(
                    key: const Key('reauth_pin_submit'),
                    onPressed: _busy ? null : _handlePin,
                    isLoading: _busy,
                    label: widget.pinSubmitLabel,
                    isFullWidth: true,
                    form: true,
                  ),
                  const SizedBox(height: KubusSpace.s13),
                ],
                Wrap(
                  spacing: KubusSpace.s13,
                  runSpacing: KubusSpace.s8,
                  children: [
                    KubusFlatLink(
                      key: const Key('reauth_cancel'),
                      onPressed: _busy
                          ? null
                          : () => Navigator.of(context)
                              .pop(SessionReauthDecision.cancelled),
                      label: widget.cancelLabel,
                    ),
                    if (showSignInFallback)
                      KubusFlatLink(
                        key: const Key('reauth_sign_in'),
                        onPressed: _busy
                            ? null
                            : () => Navigator.of(context)
                                .pop(SessionReauthDecision.signIn),
                        label: widget.signInLabel,
                      ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
