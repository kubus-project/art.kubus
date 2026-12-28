import 'package:art_kubus/services/backend_api_service.dart';
import 'package:art_kubus/l10n/app_localizations.dart';
import 'package:art_kubus/utils/kubus_family_tokens.dart';
import 'package:flutter/material.dart';

/// Says in the profile's quiet status line that the address is not verified
/// yet. A fact about the account, not an alarm.
class EmailVerificationStatusBadge extends StatefulWidget {
  const EmailVerificationStatusBadge({
    super.key,
    this.padding = EdgeInsets.zero,
  });

  /// Room around the words; it takes none while there is nothing to say.
  final EdgeInsetsGeometry padding;

  @override
  State<EmailVerificationStatusBadge> createState() =>
      _EmailVerificationStatusBadgeState();
}

class _EmailVerificationStatusBadgeState
    extends State<EmailVerificationStatusBadge> {
  bool _loaded = false;
  bool _shouldShow = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final status = await BackendApiService().getCachedSecureAccountStatus();
      final email = (status['email'] ?? '').toString().trim();
      final verified = status['emailVerified'] == true;
      if (!mounted) return;
      setState(() {
        _loaded = true;
        _shouldShow = email.isNotEmpty && !verified;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _loaded = true;
        _shouldShow = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    if (!_loaded || !_shouldShow) {
      return const SizedBox.shrink();
    }

    return Padding(
      padding: widget.padding,
      child: Text(
        AppLocalizations.of(context)!.authEmailNotVerifiedBadge,
        style: KubusFamilyType.of(context).small,
      ),
    );
  }
}
