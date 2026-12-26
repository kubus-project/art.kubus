import 'package:art_kubus/l10n/app_localizations.dart';
import 'package:flutter/material.dart';

import '../screens/support_center_screen.dart';
import '../services/account_data_export_service.dart';
import '../services/account_identity.dart';
import '../services/backend_api_service.dart';
import 'glass_components.dart';
import 'inline_loading.dart';
import 'support/support_parts.dart';
import 'common/kubus_flat_link.dart';
import 'security/recent_sign_in_sheet.dart';

enum _ExportChoice { contactSupport }

/// "Download a copy of my data" for the signed-in account, shared by the mobile
/// and desktop settings. The file is assembled by the server; the secondary
/// action keeps the support form available for anything the file does not hold.
Future<void> showAccountDataExportDialog(
  BuildContext context, {
  AccountDataExportService? service,
}) async {
  final choice = await showKubusDialog<_ExportChoice>(
    context: context,
    useBackdropFilterOverride: false,
    builder: (_) => _AccountDataExportDialog(
        service: service ?? AccountDataExportService()),
  );
  if (choice == _ExportChoice.contactSupport && context.mounted) {
    await Navigator.of(context).push(MaterialPageRoute<void>(
      builder: (_) =>
          const SupportCenterScreen(initialSection: SupportSection.contact),
    ));
  }
}

class _AccountDataExportDialog extends StatefulWidget {
  const _AccountDataExportDialog({required this.service});

  final AccountDataExportService service;

  @override
  State<_AccountDataExportDialog> createState() =>
      _AccountDataExportDialogState();
}

class _AccountDataExportDialogState extends State<_AccountDataExportDialog> {
  AuthAttempt? _attempt;
  final _account = BackendApiService().authAccountKey;
  bool get _changed =>
      BackendApiService().hasPendingAccountSwitch ||
      BackendApiService().authAccountKey != _account;
  @override
  void initState() {
    super.initState();
    AccountIdentity.addListener(_identityChanged);
  }

  @override
  void dispose() {
    _attempt?.cancel();
    AccountIdentity.removeListener(_identityChanged);
    super.dispose();
  }

  void _identityChanged() {
    if (!mounted || !_changed) return;
    final route = ModalRoute.of(context);
    if (route != null && route.isActive) route.navigator?.removeRoute(route);
  }

  final GlobalKey _downloadKey = GlobalKey();
  bool _busy = false;
  AccountDataExportOutcome? _outcome;

  /// Where the share popover is anchored on iPad: the Download button, or the
  /// dialog itself if the button is not laid out.
  Rect? _shareOrigin() {
    final box = (_downloadKey.currentContext ?? context).findRenderObject();
    if (box is! RenderBox || !box.hasSize) return null;
    return box.localToGlobal(Offset.zero) & box.size;
  }

  Future<void> _download() async {
    if (_busy || _changed) return;
    // Measured before the first await: the dialog may rebuild while the file
    // is being prepared.
    final origin = _shareOrigin();
    setState(() {
      _busy = true;
      _outcome = null;
    });
    final route = ModalRoute.of(context)!;
    bool open() => mounted && route.isActive && !_changed;
    final attempt = _attempt = AuthAttempt(accountHeld: open);
    Future<AccountDataExportOutcome> download() =>
        widget.service.run(shareOrigin: origin);
    AccountDataExportOutcome? outcome = await attempt.run(download);
    if (!mounted || !open()) return;
    if (outcome == AccountDataExportOutcome.signInTooOld) {
      final confirmed = await showRecentSignInSheet(context, attempt: attempt);
      if (!mounted || !open()) return;
      // Left without signing in: nothing failed, the button is ready again.
      outcome = confirmed ? await attempt.retry(download) : null;
      if (!mounted || !open()) return;
    }
    setState(() {
      _busy = false;
      _outcome = outcome;
    });
  }

  String? _statusText(AppLocalizations l10n) {
    if (_busy) return l10n.settingsExportPreparing;
    switch (_outcome) {
      case null:
        return null;
      case AccountDataExportOutcome.saved:
        return l10n.settingsExportReady;
      case AccountDataExportOutcome.signInRequired:
      case AccountDataExportOutcome.signInTooOld:
        return l10n.settingsExportSignInRequired;
      case AccountDataExportOutcome.tooManyRequests:
        return l10n.settingsExportTooManyRequests;
      case AccountDataExportOutcome.tooLarge:
        return l10n.settingsExportTooLarge;
      case AccountDataExportOutcome.dropped:
        return null;
      case AccountDataExportOutcome.failed:
        return l10n.settingsExportFailed;
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final scheme = Theme.of(context).colorScheme;
    final status = _statusText(l10n);
    final saved = _outcome == AccountDataExportOutcome.saved;
    // Too large to prepare: the same download cannot work a second time.
    final tooLarge = _outcome == AccountDataExportOutcome.tooLarge;

    return KubusAlertDialog(
      shape: const RoundedRectangleBorder(),
      backgroundColor: scheme.surface,
      size: KubusDialogSize.compact,
      title: Text(l10n.settingsExportDataDialogTitle),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(l10n.settingsExportDataDialogBody),
          if (status != null) ...[
            const SizedBox(height: 13),
            // What went wrong is the shared inline error (R68).
            if (_outcome != null && !saved)
              SupportError(status)
            else
              Row(
                children: [
                  if (_busy) ...[
                    const SizedBox(
                      width: 18,
                      height: 18,
                      child: InlineLoading(tileSize: 6),
                    ),
                    const SizedBox(width: 13),
                  ],
                  Expanded(
                    child: Semantics(liveRegion: true, child: Text(status)),
                  ),
                ],
              ),
          ],
        ],
      ),
      actions: saved
          ? [
              KubusFlatLink(
                label: l10n.commonClose,
                onPressed: () => Navigator.of(context).pop(),
              ),
            ]
          : [
              KubusFlatLink(
                label: tooLarge ? l10n.commonClose : l10n.commonCancel,
                onPressed: _busy ? null : () => Navigator.of(context).pop(),
              ),
              KubusFlatLink(
                label: l10n.settingsExportButton,
                onPressed: _busy
                    ? null
                    : () =>
                        Navigator.of(context).pop(_ExportChoice.contactSupport),
              ),
              if (!tooLarge)
                ElevatedButton(
                  key: _downloadKey,
                  style: supportInkStyle(context)
                      .copyWith(elevation: const WidgetStatePropertyAll(0)),
                  onPressed: _busy ? null : _download,
                  child: Text(l10n.settingsExportDownloadButton),
                ),
            ],
    );
  }
}
