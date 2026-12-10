import 'package:flutter/material.dart';

import '../../core/shell_routes.dart';
import '../../l10n/app_localizations.dart';
import '../../models/promotion.dart';
import '../../services/backend_api_service.dart';
import '../../services/contextual_auth_gate.dart';
import '../institution/institution_save_button.dart';
import '../kubus_snackbar.dart';

class HomeInstitutionActions extends StatefulWidget {
  const HomeInstitutionActions({super.key, required this.item});

  final HomeRailItem item;

  @override
  State<HomeInstitutionActions> createState() => _HomeInstitutionActionsState();
}

class _HomeInstitutionActionsState extends State<HomeInstitutionActions> {
  bool _busy = false;

  Future<void> _openFollow() async {
    if (_busy) return;
    final item = widget.item;
    final l10n = AppLocalizations.of(context)!;
    final api = BackendApiService();
    final epoch = api.authSessionEpoch;
    setState(() => _busy = true);
    try {
      final allowed = await const ContextualAuthGate().ensureAuthenticated(
        context,
        actionLabel: l10n.commonFollow,
        returnRoute: ShellRoutes.main,
      );
      if (!allowed || !mounted || epoch != api.authSessionEpoch) return;
      final following = await api.readInstitutionFollowing(item.id);
      if (!mounted || epoch != api.authSessionEpoch) return;
      final confirmed = await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          title: Text(item.title),
          content: Text(l10n.homeFollowingEventsSectionTitle),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(context).pop(),
              child: Text(l10n.commonCancel),
            ),
            TextButton(
              onPressed: () => Navigator.of(context).pop(true),
              child: Text(
                following ? l10n.homeInstitutionUnfollow : l10n.commonFollow,
              ),
            ),
          ],
        ),
      );
      if (confirmed != true || !mounted || epoch != api.authSessionEpoch) {
        return;
      }
      final updated = await api.setInstitutionFollowing(item.id, !following);
      if (!mounted || epoch != api.authSessionEpoch) return;
      ScaffoldMessenger.of(context).showKubusSnackBar(SnackBar(
        content: Text(updated
            ? l10n.commonFollowing
            : l10n.userProfileUnfollowedToast(item.title)),
      ));
    } catch (_) {
      if (!mounted || epoch != api.authSessionEpoch) return;
      ScaffoldMessenger.of(context).showKubusSnackBar(
        SnackBar(content: Text(l10n.commonActionFailedToast)),
      );
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final item = widget.item;
    final l10n = AppLocalizations.of(context)!;
    return Row(
      children: [
        TextButton(
          onPressed: _busy ? null : _openFollow,
          child: Text(l10n.commonFollow),
        ),
        InstitutionSaveButton(
          institutionId: item.id,
          title: item.title,
          subtitle: item.subtitle,
          returnRoute: ShellRoutes.main,
          sourceScreen: 'home',
        ),
      ],
    );
  }
}
