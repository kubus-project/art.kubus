import 'dart:math' as math;
import 'dart:async';

import 'package:flutter/material.dart';
import '../../../widgets/navigation/kubus_place.dart';
import '../../../core/public_entry_navigation.dart';
import '../../../widgets/navigation/kubus_family_header.dart';
import 'package:art_kubus/l10n/app_localizations.dart';
import '../../../utils/kubus_family_tokens.dart';
import '../../../widgets/states/kubus_product_states.dart';
import 'package:provider/provider.dart';
import '../../../services/share/share_service.dart';
import '../../../providers/profile_provider.dart';
import '../../../widgets/profile/profile_page_body.dart';
import '../../../widgets/profile/profile_opening.dart';
import '../../../widgets/profile/profile_opening_geometry.dart';
import '../../../widgets/detail/record_columns.dart';
import '../../../widgets/common/kubus_icon.dart';
import '../../../widgets/home/home_parts.dart';
import '../desktop_shell.dart';
import '../../../config/config.dart';
import '../../../utils/kubus_color_roles.dart';
import '../../activity/advanced_analytics_screen.dart';
import '../../../widgets/navigation/kubus_island.dart';
import '../../../widgets/community/community_post_media_carousel.dart';
import '../../../widgets/common/kubus_sheet.dart';
import '../../community/visitor_profile_base.dart';

/// Desktop user profile screen - viewing another user's profile
/// Clean card-based layout with follow/message actions
class UserProfileScreen extends VisitorProfileWidget
    with
        DesktopPageHead
    // The cover runs under the menu to the window's edge.
    implements
        KubusIslandAware {
  /// Another person belongs to Community; one's own preview to Profile.
  @override
  KubusPlace? get desktopPlace => publicPreview ? null : KubusPlace.community;

  @override
  DesktopHeadOwner desktopHeadOwner(double availableWidth) =>
      DesktopHeadOwner.shell;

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
  Object? _addressClaim;
  Object? _pendingAddressClaimRelease;
  String? _pageAddress;
  bool _pageAddressVisible = true;

  @override
  String get source => 'desktop_user_profile';

  @override
  bool get desktopLayout => true;

  @override
  void openPage(Widget screen) {
    final shellScope = DesktopShellScope.of(context);
    if (shellScope != null) {
      shellScope.pushScreen(screen);
      return;
    }

    Navigator.push(context, MaterialPageRoute(builder: (_) => screen));
  }

  @override
  void dispose() {
    PublicEntryNavigation.instance.releasePageAddress(_addressClaim);
    PublicEntryNavigation.instance.releasePageAddress(
      _pendingAddressClaimRelease,
    );
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (!widget.publicPreview) _syncPageAddress();
    return super.build(context);
  }

  @override
  Widget buildProfile(BuildContext context) {
    final isPublicEntityView = isCanonicalPublicEntityView(
      context,
      type: 'profile',
      id: widget.userId,
    );
    if (profileController.isLoadingCritical) {
      return _unreadyPage(const KubusPageLoading.reading());
    }

    // Public view keeps its way out.
    Widget withPreviewBar(Widget page) => Stack(
          children: [
            Positioned.fill(child: page),
            if (widget.publicPreview)
              Positioned(
                right: KubusGrid.outside(MediaQuery.sizeOf(context).width) + 40,
                bottom: KubusSpace.s34,
                child: ProfilePreviewBar(onExit: leavePage),
              ),
          ],
        );

    if (user == null) {
      final page = unavailablePage(
        embedded: DesktopShellScope.of(context) != null,
        onBack: _pushed ? leavePage : null,
      );
      return widget.publicPreview ? withPreviewBar(page) : page;
    }

    final roles = KubusColorRoles.of(context);
    return takeoverReady(
      Scaffold(
        backgroundColor:
            isPublicEntityView ? roles.surface : Colors.transparent,
        body: CommunityMediaViewport(
          child: withPreviewBar(
            profileBody(
              context,
              publicEntityView: isPublicEntityView,
              refreshColor: roles.active,
              onBack: leavePage,
            ),
          ),
        ),
      ),
    );
  }

  @override
  void leavePage() {
    // When this screen is shown inside DesktopShellScope (in-shell stack),
    // we must pop the shell stack instead of the app Navigator.
    final shellScope = DesktopShellScope.of(context);
    if (shellScope?.canPop ?? false) {
      shellScope!.popScreen();
      return;
    }
    final navigator = Navigator.of(context);
    if (navigator.canPop()) {
      navigator.pop();
    } else {
      // A link opened on this page: there is nothing behind it.
      navigator.pushReplacementNamed('/main');
    }
  }

  /// Analytics are the viewer's own: offered on their own profile only.
  @override
  List<ProfileHeadAction> get extraActions {
    final viewedId = user?.id.trim() ?? '';
    if (widget.publicPreview ||
        !AppConfig.isFeatureEnabled('analytics') ||
        viewedId.isEmpty ||
        !context.read<ProfileProvider>().isCurrentAccount(viewedId)) {
      return const [];
    }
    return [
      ProfileHeadAction(
        glyph: KubusGlyph.chart,
        tooltip: AppLocalizations.of(context)!.navigationScreenAnalytics,
        onPressed: () => _openAnalyticsDialog(viewedId),
      ),
    ];
  }

  void _syncPageAddress() {
    final target = shareTarget;
    final nextAddress = target == null
        ? null
        : ShareService()
            .buildShareUrl(
              target,
              locale: Localizations.localeOf(context).languageCode,
            )
            .path;
    final shell = DesktopShellScope.of(context);
    final visible = shell?.isCurrentScreen?.call(widget) ?? true;
    final changed =
        nextAddress != _pageAddress || visible != _pageAddressVisible;

    _pageAddress = nextAddress;
    _pageAddressVisible = visible;
    if (nextAddress == null) {
      final claim = _addressClaim;
      if (claim != null) {
        _addressClaim = null;
        _pendingAddressClaimRelease = claim;
        WidgetsBinding.instance.addPostFrameCallback((_) {
          PublicEntryNavigation.instance.releasePageAddress(claim);
          if (identical(_pendingAddressClaimRelease, claim)) {
            _pendingAddressClaimRelease = null;
          }
        });
      }
      return;
    }

    _addressClaim ??= PublicEntryNavigation.instance.claimPageAddress(
      context,
      address: () => _pageAddressVisible ? _pageAddress : null,
      restore: (_) => false,
    );
    if (changed) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) PublicEntryNavigation.instance.visibilityChanged();
      });
    }
  }

  bool get _pushed =>
      !KubusIslandScope.railHasBackOf(context) &&
      ((DesktopShellScope.of(context)?.canPop ?? false) ||
          (ModalRoute.of(context)?.canPop ?? false));

  Widget _unreadyPage(Widget body) {
    final pushed = _pushed;
    final window = MediaQuery.sizeOf(context).width;
    final outside = KubusGrid.outside(window);
    final inset = KubusIslandScope.maybeOf(context)?.uprightInset ?? 0.0;
    return holdProfileUrl(
      Scaffold(
        backgroundColor: KubusFamilyColors.of(context).ground,
        body: Column(
          children: [
            if (pushed)
              Padding(
                // Where every family page has its Back.
                padding: EdgeInsets.only(
                  left: outside + KubusGrid.forWidth(window).gutter,
                  top: KubusFamilySquare.top,
                ),
                child: Align(
                  alignment: AlignmentDirectional.centerStart,
                  child: HomeSquare(
                    KubusGlyph.back,
                    AppLocalizations.of(context)!.commonBack,
                    leavePage,
                    key: const Key('page_back'),
                  ),
                ),
              ),
            Expanded(
              child: LayoutBuilder(
                builder: (context, box) {
                  // The edge the loaded profile has in this room. It runs under
                  // the rail; these states stand beside it, on the same edge.
                  final width = box.maxWidth;
                  final edge = width >= KubusGrid.desktopFrom
                      ? KubusGrid.outside(width) +
                          ProfileOpeningGeometry.desktop(width: width)
                              .contentLeft
                      : (width - math.min(width, 534)) / 2 + KubusSpace.s21;
                  return Padding(
                    padding: EdgeInsets.only(left: inset),
                    child: RecordColumns(
                      contentEdge:
                          edge - inset - KubusGrid.outside(width - inset),
                      child: body,
                    ),
                  );
                },
              ),
            ),
            // Public view keeps its way out while the page is read, or failed.
            if (widget.publicPreview)
              Padding(
                padding: EdgeInsets.only(
                    right: outside + 40, bottom: KubusSpace.s34),
                child: Align(
                  alignment: AlignmentDirectional.centerEnd,
                  child: ProfilePreviewBar(onExit: leavePage),
                ),
              ),
          ],
        ),
      ),
    );
  }

  void _openAnalyticsDialog(String wallet) {
    final l10n = AppLocalizations.of(context)!;
    unawaited(showKubusSheet<void>(
      context: context,
      title: l10n.navigationScreenAnalytics,
      builder: (sheetContext) {
        void open(AnalyticsExperienceContext start) {
          Navigator.pop(sheetContext);
          openPage(
            AdvancedAnalyticsScreen(
              statType: '',
              walletAddress: wallet,
              initialContext: start,
              contexts: const <AnalyticsExperienceContext>[
                AnalyticsExperienceContext.profile,
                AnalyticsExperienceContext.community,
              ],
            ),
          );
        }

        return Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            KubusOptionRow(
              label: l10n.profileAnalyticsProfileTitle,
              subtitle: Text(l10n.desktopProfileAnalyticsProfileSubtitle),
              onTap: () => open(AnalyticsExperienceContext.profile),
            ),
            KubusOptionRow(
              label: l10n.profileAnalyticsCommunityTitle,
              subtitle: Text(l10n.desktopProfileAnalyticsCommunitySubtitle),
              onTap: () => open(AnalyticsExperienceContext.community),
            ),
          ],
        );
      },
    ));
  }
}
