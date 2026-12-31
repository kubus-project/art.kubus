import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../l10n/app_localizations.dart';
import '../../providers/profile_provider.dart';
import '../home/home_parts.dart' show HomeLink, HomeMessage;
import '../navigation/kubus_island.dart';
import '../navigation/kubus_page.dart';
import '../navigation/kubus_place.dart';
import '../states/kubus_product_states.dart';
import 'family_page_measure.dart';

/// The own profile while none is held: it is being read, the read failed, or
/// the session ended under the page. Nothing of a former account is painted.
class AbsentOwnProfile extends StatelessWidget {
  const AbsentOwnProfile({super.key, required this.hosted});

  /// In the desktop shell, which owns the menu and Back; otherwise the phone's
  /// fifth tab.
  final bool hosted;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final profile = context.watch<ProfileProvider>();
    if (!profile.isGuest && !profile.isAccountUnread) {
      return Scaffold(
        backgroundColor: Colors.transparent,
        body: Padding(
          padding: EdgeInsets.only(
            left: hosted
                ? KubusIslandScope.maybeOf(context)?.uprightInset ?? 0
                : 0,
          ),
          child: KubusPageLoading(label: l10n.commonLoading),
        ),
      );
    }
    return FamilyPageMeasure(
      child: KubusPage(
        title: l10n.commonYou,
        place: KubusPlace.profile,
        isTab: !hosted,
        embedded: hosted,
        shellMenu: hosted,
        slivers: [
          SliverToBoxAdapter(
            child: profile.isGuest
                ? HomeMessage(
                    l10n.authSignInToContinue,
                    action: HomeLink(
                      l10n.commonSignIn,
                      () => Navigator.of(context).pushNamed('/sign-in'),
                      ink: true,
                      start: true,
                    ),
                  )
                : HomeMessage(
                    l10n.commonDidNotLoad,
                    retry: profile.readAccountAgain,
                  ),
          ),
        ],
      ),
    );
  }
}
