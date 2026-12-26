import 'dart:convert';

import 'package:art_kubus/config/config.dart';
import 'package:art_kubus/l10n/app_localizations.dart';
import 'package:art_kubus/services/backend_api_service.dart';
import 'package:art_kubus/widgets/common/kubus_icon.dart';
import 'package:art_kubus/widgets/profile/profile_account_notice.dart';
import 'package:art_kubus/widgets/profile/profile_account_rows.dart';
import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

class SecureAccountBannerCard extends StatefulWidget {
  const SecureAccountBannerCard({
    super.key,
    this.padding = EdgeInsets.zero,
    this.bottomSpacing = 0,
    this.onVisibilityResolved,
    this.asRow = false,
  });

  /// A quiet row of the profile's account part. It is a place rather than a
  /// prompt, so it stays for as long as there is no password.
  final bool asRow;

  final EdgeInsetsGeometry padding;
  final double bottomSpacing;

  /// Reports whether the banner actually renders once its async state
  /// resolves (and again whenever that changes, e.g. on dismiss), so
  /// grouping sections can decide their own chrome.
  final ValueChanged<bool>? onVisibilityResolved;

  @override
  State<SecureAccountBannerCard> createState() =>
      _SecureAccountBannerCardState();
}

class _SecureAccountBannerCardState extends State<SecureAccountBannerCard> {
  static const Duration _statusCacheTtl = Duration(hours: 6);

  bool _loaded = false;
  bool _shouldShow = false;
  bool _hasEmail = false;
  bool _hasPassword = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load({bool forceRefresh = false}) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final dismissed =
          prefs.getBool(PreferenceKeys.secureAccountPromptDismissedV1) ?? false;
      // Read and kept for this account only.
      final account = BackendApiService().authAccountKey;
      var hasEmail = false;
      var hasPassword = false;
      var emailAuthEnabled = true;
      var loadedFromCache = false;

      final cachedRaw =
          (prefs.getString(PreferenceKeys.secureAccountStatusCacheV1) ?? '')
              .trim();
      final cachedTs =
          prefs.getInt(PreferenceKeys.secureAccountStatusCacheTsV1) ?? 0;
      final nowMs = DateTime.now().millisecondsSinceEpoch;

      if (!forceRefresh && cachedRaw.isNotEmpty && cachedTs > 0) {
        final cacheAgeMs = nowMs - cachedTs;
        if (cacheAgeMs >= 0 && cacheAgeMs <= _statusCacheTtl.inMilliseconds) {
          try {
            final decoded = jsonDecode(cachedRaw);
            if (decoded is Map<String, dynamic> &&
                account.isNotEmpty &&
                decoded['accountId'] == account) {
              hasEmail = decoded['hasEmail'] == true;
              hasPassword = decoded['hasPassword'] == true;
              emailAuthEnabled = decoded['emailAuthEnabled'] != false;
              loadedFromCache = true;
            }
          } catch (_) {
            // Ignore malformed cache and continue with live fetch.
          }
        }
      }

      if (!loadedFromCache) {
        try {
          final api = BackendApiService();
          // Captured before the request: a sign-out meanwhile must not cache the
          // status of the account that just left.
          final sessionEpoch = api.authSessionEpoch;
          final status = await api.getAccountSecurityStatus();
          hasEmail = status['hasEmail'] == true;
          hasPassword = status['hasPassword'] == true;
          emailAuthEnabled = status['emailAuthEnabled'] != false;

          if (api.authSessionEpoch == sessionEpoch) {
            await prefs.setString(
              PreferenceKeys.secureAccountStatusCacheV1,
              jsonEncode({
                'accountId': api.authAccountKey,
                'hasEmail': hasEmail,
                'hasPassword': hasPassword,
                'emailAuthEnabled': emailAuthEnabled,
              }),
            );
          }
          if (api.authSessionEpoch == sessionEpoch) {
            await prefs.setInt(
              PreferenceKeys.secureAccountStatusCacheTsV1,
              nowMs,
            );
          }
        } catch (_) {
          final api = BackendApiService();
          final tokenEmail = (api.getCurrentAuthEmail() ?? '').trim();
          final storedEmail =
              ((await api.getCachedSecureAccountStatus())['email'] ?? '')
                  .toString()
                  .trim();
          hasEmail = storedEmail.isNotEmpty || tokenEmail.isNotEmpty;
          // Legacy backend fallback: if we can only infer email, assume password is set too.
          hasPassword = hasEmail;
        }
      }

      if (!mounted) return;
      setState(() {
        _loaded = true;
        _hasEmail = hasEmail;
        _hasPassword = hasPassword;
        _shouldShow = emailAuthEnabled &&
            (widget.asRow || !dismissed) &&
            !(hasEmail && hasPassword);
      });
      widget.onVisibilityResolved?.call(_shouldShow);
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _loaded = true;
        _shouldShow = false;
      });
      widget.onVisibilityResolved?.call(false);
    }
  }

  Future<void> _dismiss() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setBool(PreferenceKeys.secureAccountPromptDismissedV1, true);
    } catch (_) {}
    if (!mounted) return;
    setState(() => _shouldShow = false);
    widget.onVisibilityResolved?.call(false);
  }

  Future<void> _openSecureAccount() async {
    await Navigator.of(context).pushNamed('/secure-account');
    if (!mounted) return;
    await _load(forceRefresh: true);
  }

  @override
  Widget build(BuildContext context) {
    if (!_loaded || !_shouldShow) {
      return const SizedBox.shrink();
    }

    final l10n = AppLocalizations.of(context)!;
    final title = _hasEmail && !_hasPassword
        ? l10n.authSecureAccountAddPasswordTitle
        : l10n.authSecureAccountTitle;
    final subtitle = _hasEmail && !_hasPassword
        ? l10n.authSecureAccountBannerAddPasswordSubtitle
        : l10n.authSecureAccountFormDefaultSubtitle;

    if (widget.asRow) {
      return ProfileAccountRow(
        glyph: KubusGlyph.lock,
        label: title,
        onPressed: _openSecureAccount,
      );
    }

    Widget card = ProfileAccountNotice(
      glyph: KubusGlyph.lock,
      title: title,
      text: subtitle,
      action: l10n.authSecureAccountBannerCta,
      onAction: _openSecureAccount,
      dismissLabel: l10n.commonNotNow,
      onDismiss: _dismiss,
    );

    if (widget.padding != EdgeInsets.zero) {
      card = Padding(padding: widget.padding, child: card);
    }

    final bottom = widget.bottomSpacing;
    if (bottom <= 0) return card;

    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        card,
        SizedBox(height: bottom),
      ],
    );
  }
}
