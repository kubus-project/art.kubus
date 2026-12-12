import 'package:flutter/material.dart';

import '../../l10n/app_localizations.dart';
import '../../models/community_group.dart';
import '../../providers/community_hub_provider.dart';
import '../kubus_snackbar.dart';

/// One form owns one route. Its response must never dismiss a later route.
class CommunityGroupCreation {
  CommunityGroupCreation(this.hub);
  final CommunityHubProvider hub;
  final name = TextEditingController();
  final description = TextEditingController();
  bool creating = false;
  ModalRoute<dynamic>? _route;

  void attach(BuildContext context) {
    if (_route != null) return;
    final route = _route = ModalRoute.of(context)!;
    final stop = hub.listenForAccountReset(() {
      if (route.isActive) route.navigator?.removeRoute(route);
    });
    route.completed.whenComplete(() {
      stop();
      name.dispose();
      description.dispose();
    });
  }

  Future<CommunityGroupSummary?> submit(
      BuildContext context, StateSetter update,
      {bool isPublic = true}) async {
    if (creating || name.text.trim().isEmpty) return null;
    update(() => creating = true);
    final route = _route!;
    try {
      final result = await hub.createGroup(
          name: name.text.trim(),
          description:
              description.text.trim().isEmpty ? null : description.text.trim(),
          isPublic: isPublic);
      if (!context.mounted || !route.isCurrent) return null;
      if (result == null) throw const FormatException('Missing group');
      route.navigator!.pop();
      return result;
    } catch (_) {
      if (context.mounted && route.isCurrent) {
        update(() => creating = false);
        ScaffoldMessenger.of(context).showKubusSnackBar(SnackBar(
            content: Text(AppLocalizations.of(context)!
                .communityCreateGroupFailedToast)));
      }
      return null;
    }
  }
}
