import 'dart:async';

import 'package:flutter/material.dart';
import 'package:art_kubus/l10n/app_localizations.dart';
import 'package:provider/provider.dart';
import '../../providers/themeprovider.dart';
import '../../widgets/community/community_post_media_carousel.dart';
import '../../widgets/states/kubus_product_states.dart';
import '../desktop/desktop_shell_scope.dart';
import '../../utils/kubus_color_roles.dart';
import '../../widgets/profile/profile_opening.dart';
import '../../utils/kubus_family_tokens.dart';
import '../../widgets/common/kubus_icon.dart';
import '../../widgets/home/home_parts.dart';
import '../../widgets/navigation/kubus_island.dart' show KubusIslandScope;
import '../../widgets/navigation/kubus_phone_detail_frame.dart';
import '../../widgets/navigation/kubus_place.dart';
import '../../widgets/navigation/kubus_rail_ground.dart';
import 'visitor_profile_base.dart';

class UserProfileScreen extends VisitorProfileWidget {
  const UserProfileScreen({
    super.key,
    required super.userId,
    super.username,
    super.heroTag,
    super.initialPackage,
    super.initialPackageFuture,
    super.initialCriticalPackage,
    super.initialCriticalPackageFuture,
    super.initialExtendedPackageFuture,
    super.publicPreview,
  });

  @override
  State<UserProfileScreen> createState() => _UserProfileScreenState();
}

class _UserProfileScreenState extends State<UserProfileScreen>
    with VisitorProfileBase<UserProfileScreen> {
  @override
  String get source => 'user_profile';

  @override
  bool get desktopLayout => false;

  @override
  void openPage(Widget page) => Navigator.push(
        context,
        MaterialPageRoute<void>(builder: (_) => page),
      );

  @override
  void leavePage() => Navigator.of(context).maybePop();

  /// The page while its person is read: Back where the loaded page has it, and
  /// the family's mark under it.
  Widget _waitingPage({required bool canonical}) => holdProfileUrl(
        Scaffold(
          backgroundColor: canonical
              ? KubusColorRoles.of(context).surface
              : KubusFamilyColors.of(context).ground,
          body: LayoutBuilder(
            builder: (context, box) {
              final gutter = KubusGrid.forWidth(box.maxWidth).gutter;
              final top = KubusStatusGround.clear(
                context,
                box.maxWidth >= KubusGrid.tabletFrom ? gutter : KubusSpace.s34,
              );
              return Stack(
                children: [
                  if (Navigator.of(context).canPop() &&
                      !KubusIslandScope.railHasBackOf(context))
                    Positioned(
                      left: gutter,
                      top: top,
                      child: HomeSquare(
                        KubusGlyph.back,
                        AppLocalizations.of(context)!.commonBack,
                        () => unawaited(Navigator.of(context).maybePop()),
                        key: const Key('page_back'),
                      ),
                    ),
                  Positioned(
                    left: gutter,
                    top: top + 48 + KubusSpace.s34,
                    child: const KubusPageLoading.mark(),
                  ),
                ],
              );
            },
          ),
        ),
      );

  @override
  Widget buildProfile(BuildContext context) {
    if (profileController.isLoadingCritical || user != null) {
      return _withPhoneIsland(context, _buildProfilePage(context));
    }
    final page = unavailablePage();
    // Public view keeps its way out.
    return widget.publicPreview ? _withPhoneIsland(context, page) : page;
  }

  Widget _withPhoneIsland(BuildContext context, Widget child) {
    return KubusPhoneDetailFrame(
      place: viewerIsSubject || widget.publicPreview
          ? KubusPlace.profile
          : KubusPlace.community,
      showIsland: !widget.publicPreview,
      bottomBar: widget.publicPreview
          ? ProfilePreviewBar(
              phone: true,
              onExit: () => Navigator.of(context).maybePop(),
            )
          : null,
      child: child,
    );
  }

  Widget _buildProfilePage(BuildContext context) {
    final isPublicEntityView = isCanonicalPublicEntityView(
      context,
      type: 'profile',
      id: widget.userId,
    );
    if (profileController.isLoadingCritical || user == null) {
      return _waitingPage(canonical: isPublicEntityView);
    }

    final roles = KubusColorRoles.of(context);
    final scaffold = Scaffold(
      backgroundColor: isPublicEntityView ? roles.surface : Colors.transparent,
      body: CommunityMediaViewport(
        child: profileBody(
          context,
          publicEntityView: isPublicEntityView,
          refreshColor: isPublicEntityView
              ? roles.active
              : Provider.of<ThemeProvider>(context).accentColor,
          onBack: Navigator.of(context).canPop()
              ? () => Navigator.of(context).maybePop()
              : null,
        ),
      ),
    );
    return takeoverReady(
      isPublicEntityView
          ? scaffold
          : ColoredBox(color: roles.ground, child: scaffold),
    );
  }
}
