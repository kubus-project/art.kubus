import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../l10n/app_localizations.dart';
import '../../providers/profile_provider.dart';
import '../../services/backend_api_service.dart';
import '../../services/contextual_auth_gate.dart';
import '../../providers/institution_provider.dart';
import '../common/kubus_account_watch.dart';
import '../common/kubus_icon.dart';
import '../common/kubus_square_button.dart';
import '../common/programme_load_failure.dart';
import '../kubus_snackbar.dart';

/// Venue subscriptions never use the linked account's follow or saved status.
class InstitutionFollowButton extends StatelessWidget {
  const InstitutionFollowButton(
      {super.key, required this.institutionId, required this.returnRoute});
  final String institutionId;
  final String returnRoute;

  @override
  Widget build(BuildContext context) {
    final profile = context.watch<ProfileProvider?>();
    if (profile == null) return const SizedBox.shrink();
    final l10n = AppLocalizations.of(context)!;
    final api = BackendApiService();
    final account = profile.currentUser?.accountId?.trim() ?? '';
    if (profile.isAccountArriving) {
      return KubusSquareButton(
        outlined: true,
        icon: KubusGlyph.institution,
        label: l10n.commonLoading,
        onPressed: null,
      );
    }
    if (profile.isAccountUnread) {
      return ProgrammeLoadFailure(
          message: l10n.institutionFollowDidNotLoad,
          onRetry: profile.readAccountAgain);
    }
    if (!profile.isSignedIn) {
      return KubusSquareButton(
        // Beside the ink action of the opening this one stands in outline.
        outlined: true,
        icon: KubusGlyph.institution,
        label: l10n.institutionFollowVenue,
        onPressed: () async {
          // A generic pending follow is a user follow and must not be replayed
          // against this venue. Return here for the signed-in choice.
          await const ContextualAuthGate().ensureAuthenticated(context,
              actionLabel: l10n.institutionFollowVenue.toLowerCase(),
              actionType: PendingActionType.follow,
              targetType: PendingActionTargetType.institution,
              returnRoute: returnRoute,
              sourceScreen: 'institution_detail',
              body: l10n.activationGateFollowVenueAgainBody(
                  l10n.institutionFollowVenue));
        },
      );
    }
    if (!api.isSessionOfAccount(account) || api.hasPendingAccountSwitch) {
      return const SizedBox.shrink();
    }
    final provider = context.watch<InstitutionProvider?>();
    if (provider == null) return const SizedBox.shrink();
    final state = provider.venueFollowState(account, institutionId);
    if (state == null) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (context.mounted &&
            identical(context.read<InstitutionProvider?>(), provider) &&
            provider.venueFollowState(account, institutionId) == null) {
          provider.refreshVenueFollow(account, institutionId);
        }
      });
    }
    if (state == VenueFollowState.failed) {
      return ProgrammeLoadFailure(
          message: l10n.institutionFollowDidNotLoad,
          onRetry: () => provider.refreshVenueFollow(account, institutionId));
    }
    final following = state == VenueFollowState.followed;
    final busy = state == null || state == VenueFollowState.loading;
    return KubusSquareButton(
      outlined: true,
      onPressed: busy
          ? null
          : () async {
              final messenger = ScaffoldMessenger.maybeOf(context);
              final sameAccount = kubusSameAccount(context);
              final arrived = await provider.refreshVenueFollow(
                  account, institutionId,
                  following: !following);
              if (arrived || !sameAccount()) return;
              messenger?.showKubusSnackBar(SnackBar(
                  content: Text(l10n.userProfileFollowUpdateFailedToast)));
            },
      icon: following ? KubusGlyph.check : KubusGlyph.institution,
      label: busy
          ? l10n.commonLoading
          : following
              ? l10n.institutionUnfollowVenue
              : l10n.institutionFollowVenue,
    );
  }
}
