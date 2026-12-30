import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../core/public_entry_navigation.dart';
import '../../providers/main_tab_provider.dart';
import '../../widgets/navigation/kubus_island.dart';
import '../../widgets/navigation/kubus_over_shell.dart';
import '../../widgets/navigation/kubus_phone_detail_frame.dart';
import '../../widgets/navigation/kubus_place.dart';
import '../../widgets/navigation/kubus_rail_ground.dart';

import '../../utils/design_tokens.dart';
import '../../utils/kubus_color_roles.dart';
import '../../utils/kubus_family_tokens.dart';
import '../../widgets/common/kubus_offset_block.dart';
import '../../widgets/common/kubus_screen_header.dart';
import '../../widgets/common/kubus_square_title.dart';
import '../../widgets/navigation/kubus_family_header.dart';
import '../../providers/public_entity_takeover_provider.dart';
import '../../services/share/share_deep_link_parser.dart';
import '../../services/share/share_types.dart';

/// Pages that draw their own heading implement this contract. Unmarked
/// content uses the ordinary shell strip. Public-view data semantics do not
/// change which page owns its heading.
mixin DesktopPageHead on Widget {
  DesktopHeadOwner desktopHeadOwner(double availableWidth) =>
      DesktopHeadOwner.page;

  /// Only passive covers with a clear top-left corner can sit under Back.
  bool get desktopBackOverCover => false;

  /// A full-bleed page positions Back itself and consumes the host callback.
  bool get ownsDesktopBack => false;

  /// The page is given the whole window and keeps the centred columns itself.
  /// Otherwise the shell holds it to them, so every page starts on one line.
  bool get fillsWindow => ownsDesktopBack;

  /// The place this page belongs to, where that is a property of the record
  /// and not of where the reader came from. The rail then marks it, as the
  /// page's own island does on a phone.
  KubusPlace? get desktopPlace => null;
}

enum DesktopHeadOwner { shell, page }

/// Shell-hosted pages whose title depends on live page state or locale.
abstract interface class DesktopStripTitle implements Widget {
  String desktopStripTitle(BuildContext context);
}

/// Shell-hosted pages with one small control that belongs to the word: under
/// its high end, or among the strip's actions where the page has no word.
abstract interface class DesktopStripCorner implements Widget {
  Widget desktopStripCorner(BuildContext context);
}

/// A standalone page has no presentation, even inside a desktop shell.
class DesktopPagePresentation extends InheritedWidget {
  const DesktopPagePresentation._({
    required this.owner,
    required this.isPublicEntityView,
    required this.onBack,
    required this.onBackHandlerChanged,
    required this.backHandlerTarget,
    required _DesktopSubScreenState host,
    required super.child,
  }) : _host = host;

  final DesktopHeadOwner owner;
  final bool isPublicEntityView;
  final VoidCallback? onBack;
  final ValueChanged<bool Function()?> onBackHandlerChanged;

  /// Exact shell entry owning the registered Back handler.
  final Object backHandlerTarget;
  final _DesktopSubScreenState _host;

  static DesktopPagePresentation? maybeOf(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<DesktopPagePresentation>();

  /// A multi-step page can consume Back before it leaves the shell stack.
  VoidCallback interceptBack(bool Function() handler) {
    _host._stepBack = handler;
    onBackHandlerChanged(handler);
    return () {
      if (_host._stepBack == handler) {
        _host._stepBack = null;
        onBackHandlerChanged(null);
      }
    };
  }

  @override
  bool updateShouldNotify(DesktopPagePresentation oldWidget) =>
      owner != oldWidget.owner ||
      isPublicEntityView != oldWidget.isPublicEntityView ||
      onBack != oldWidget.onBack ||
      !identical(backHandlerTarget, oldWidget.backHandlerTarget);
}

/// Returns true only for the exact stable-ID canonical entity route that
/// seeded the public Flutter takeover. Ordinary in-app shares do not qualify.
bool matchesCanonicalPublicEntry({
  required PublicEntityTakeoverTarget? seededTarget,
  required ShareDeepLinkTarget requestedTarget,
}) {
  if (seededTarget == null) {
    return false;
  }

  final requestedType = switch (requestedTarget.type) {
    ShareEntityType.artwork => 'artwork',
    ShareEntityType.profile => 'profile',
    ShareEntityType.event => 'event',
    ShareEntityType.exhibition => 'exhibition',
    ShareEntityType.collection => 'collection',
    ShareEntityType.post => 'post',
    ShareEntityType.nft => 'collectible',
    ShareEntityType.institution => 'institution',
    ShareEntityType.marker => null,
  };
  if (requestedType == null ||
      seededTarget.type != requestedType ||
      seededTarget.id != requestedTarget.id.trim()) {
    return false;
  }

  final locale = requestedTarget.localeCode;
  if (locale != 'en' && locale != 'sl') return false;
  final segment = switch (requestedTarget.type) {
    ShareEntityType.artwork => locale == 'sl' ? 'umetnine' : 'artworks',
    ShareEntityType.profile => locale == 'sl' ? 'profili' : 'profiles',
    ShareEntityType.event => locale == 'sl' ? 'dogodki' : 'events',
    ShareEntityType.exhibition => locale == 'sl' ? 'razstave' : 'exhibitions',
    ShareEntityType.collection => locale == 'sl' ? 'zbirke' : 'collections',
    ShareEntityType.post => locale == 'sl' ? 'objave' : 'posts',
    ShareEntityType.nft =>
      locale == 'sl' ? 'zbirateljski-predmeti' : 'collectibles',
    ShareEntityType.institution =>
      locale == 'sl' ? 'institucije' : 'institutions',
    ShareEntityType.marker => null,
  };
  if (segment == null) return false;
  final requestedPath =
      '/$locale/$segment/${Uri.encodeComponent(requestedTarget.id.trim())}';
  return requestedPath == seededTarget.path;
}

/// Accepts either localized canonical address only when both still identify
/// the exact public entry that seeded this app instance.
bool matchesLocalizedCanonicalPublicEntryAddress({
  required PublicEntityTakeoverTarget? seededTarget,
  required ShareDeepLinkTarget requestedTarget,
  required Uri browserUri,
}) {
  if (seededTarget == null) {
    return false;
  }
  final pathSegments = Uri.tryParse(seededTarget.path)?.pathSegments;
  final locale =
      pathSegments == null || pathSegments.isEmpty ? null : pathSegments.first;
  if ((locale != 'en' && locale != 'sl') ||
      (requestedTarget.localeCode != 'en' &&
          requestedTarget.localeCode != 'sl')) {
    return false;
  }
  final seededLocaleTarget = ShareDeepLinkTarget(
    type: requestedTarget.type,
    id: requestedTarget.id,
    localeCode: locale,
  );
  if (!matchesCanonicalPublicEntry(
    seededTarget: seededTarget,
    requestedTarget: seededLocaleTarget,
  )) {
    return false;
  }

  final englishPath = _localizedCanonicalPublicEntryPath(
    requestedTarget.type,
    requestedTarget.id,
    'en',
  );
  final slovenianPath = _localizedCanonicalPublicEntryPath(
    requestedTarget.type,
    requestedTarget.id,
    'sl',
  );
  // The language may change; the query and the fragment belong to the link.
  final seededRoute = Uri.tryParse(seededTarget.browserRoute);
  return seededRoute != null &&
      browserUri.query == seededRoute.query &&
      browserUri.fragment == seededRoute.fragment &&
      (PublicEntryNavigation.matchesEntryPath(
            canonicalPath: englishPath,
            browserPath: browserUri.path,
          ) ||
          PublicEntryNavigation.matchesEntryPath(
            canonicalPath: slovenianPath,
            browserPath: browserUri.path,
          ));
}

String? _localizedCanonicalPublicEntryPath(
  ShareEntityType type,
  String id,
  String locale,
) {
  final segment = switch (type) {
    ShareEntityType.artwork => locale == 'sl' ? 'umetnine' : 'artworks',
    ShareEntityType.profile => locale == 'sl' ? 'profili' : 'profiles',
    ShareEntityType.event => locale == 'sl' ? 'dogodki' : 'events',
    ShareEntityType.exhibition => locale == 'sl' ? 'razstave' : 'exhibitions',
    ShareEntityType.collection => locale == 'sl' ? 'zbirke' : 'collections',
    ShareEntityType.post => locale == 'sl' ? 'objave' : 'posts',
    ShareEntityType.nft =>
      locale == 'sl' ? 'zbirateljski-predmeti' : 'collectibles',
    ShareEntityType.institution =>
      locale == 'sl' ? 'institucije' : 'institutions',
    ShareEntityType.marker => null,
  };
  if (segment == null) {
    return null;
  }
  return '/$locale/$segment/${Uri.encodeComponent(id.trim())}';
}

/// Keeps the mobile Navigator route identifiable as the exact browser entry
/// only while that entry still owns the address.
String? canonicalPublicEntryRouteName({
  required bool isWeb,
  required PublicEntityTakeoverTarget? seededTarget,
  required ShareDeepLinkTarget requestedTarget,
  required Uri browserUri,
}) {
  if (!isWeb ||
      seededTarget == null ||
      !matchesLocalizedCanonicalPublicEntryAddress(
        seededTarget: seededTarget,
        requestedTarget: requestedTarget,
        browserUri: browserUri,
      )) {
    return null;
  }
  return seededTarget.browserRoute;
}

/// Resolves whether this exact canonical entity is in its public view on both
/// desktop and compact Flutter navigation. Desktop shell state wins when
/// present; compact routes require the exact seeded type, stable ID and path.
bool isCanonicalPublicEntityView(
  BuildContext context, {
  required String type,
  required String id,
}) {
  final shellScope = DesktopShellScope.of(context);
  if (shellScope?.isPublicEntityView ?? false) return true;

  try {
    return context.read<PublicEntityTakeoverProvider>().matchesCanonicalPath(
          type: type,
          id: id,
          pathname: Uri.base.path,
        );
  } catch (_) {
    return false;
  }
}

/// Where one page stands in the shell's stack: its own entry, whether there is
/// something to go back to from it, and how many pages lie over it. A page
/// that stays mounted under another must not take on the top page's identity.
class DesktopShellPage extends InheritedWidget {
  const DesktopShellPage({
    super.key,
    required this.identity,
    required this.canPop,
    required this.pagesAbove,
    required super.child,
  });

  final Object? identity;
  final bool canPop;
  final int pagesAbove;

  bool get covered => pagesAbove > 0;

  @override
  bool updateShouldNotify(DesktopShellPage oldWidget) =>
      !identical(identity, oldWidget.identity) ||
      canPop != oldWidget.canPop ||
      pagesAbove != oldWidget.pagesAbove;
}

/// Provides in-shell navigation for subscreens that should appear in the main
/// content area instead of pushing a fullscreen route.
///
/// Usage:
/// ```dart
/// DesktopShellScope.of(context)?.pushScreen(const MySubScreen());
/// // or pop back:
/// DesktopShellScope.of(context)?.popScreen();
/// // or switch tabs:
/// DesktopShellScope.of(context)?.navigateToRoute('/community');
/// ```
class DesktopShellScope extends InheritedWidget {
  final void Function(Widget screen) pushScreen;
  final void Function(Widget screen)? replaceScreen;

  /// Pushes an owned screen and returns its exact shell entry identity.
  final Object? Function(Widget screen)? pushScreenReturningIdentity;

  /// Stable identity of the shell stack entry currently being hosted.
  final Object? currentScreenIdentity;

  /// Removes only the matching entry, even when another entry is above it.
  final bool Function(Object identity)? removeScreen;

  /// Keeps platform Back on the same registered decision as the page's Back.
  final void Function(Object identity, bool Function()? handler)?
      onBackHandlerChanged;

  /// A page with something to lose hands over the question to ask before the
  /// shell takes it away. The answer is null while there is nothing to ask.
  final void Function(Object owner, Future<bool>? Function()? ask)?
      holdDeparture;

  /// A completed request may dismiss only the page that started it.
  final bool Function(Widget screen)? isCurrentScreen;

  /// Read-only contract visibility for shell history cleanup tests.
  @visibleForTesting
  final int backHandlerCountForTesting;

  final VoidCallback popScreen;
  final void Function(String route) navigateToRoute;
  final bool Function()? activateMap;
  final ValueChanged<KubusPlace>? openPlace;
  final VoidCallback openNotifications;
  final void Function(DesktopFunctionsPanel panel, {Widget? content})
      openFunctionsPanel;
  final void Function(Widget content) setFunctionsPanelContent;
  final VoidCallback closeFunctionsPanel;
  final bool canPop;
  final bool isPublicEntityView;

  /// A page stands over the one reading this scope. A covered page stays
  /// mounted but must not hold Back or leave on the top page's behalf.
  bool get isCovered => pagesAbove > 0;

  /// How many of the shell's pages stand over the one reading this scope.
  final int pagesAbove;

  const DesktopShellScope({
    super.key,
    required this.pushScreen,
    this.replaceScreen,
    this.pushScreenReturningIdentity,
    this.currentScreenIdentity,
    this.removeScreen,
    this.onBackHandlerChanged,
    this.holdDeparture,
    this.isCurrentScreen,
    this.backHandlerCountForTesting = 0,
    required this.popScreen,
    required this.navigateToRoute,
    this.activateMap,
    this.openPlace,
    required this.openNotifications,
    required this.openFunctionsPanel,
    required this.setFunctionsPanelContent,
    required this.closeFunctionsPanel,
    required this.canPop,
    this.isPublicEntityView = false,
    this.pagesAbove = 0,
    required super.child,
  });

  /// The same shell as one page of its stack sees it.
  DesktopShellScope _forPage(DesktopShellPage page) => DesktopShellScope(
        pushScreen: pushScreen,
        replaceScreen: replaceScreen,
        pushScreenReturningIdentity: pushScreenReturningIdentity,
        currentScreenIdentity: page.identity,
        removeScreen: removeScreen,
        onBackHandlerChanged: onBackHandlerChanged,
        holdDeparture: holdDeparture,
        isCurrentScreen: isCurrentScreen,
        backHandlerCountForTesting: backHandlerCountForTesting,
        popScreen: page.covered ? () {} : popScreen,
        navigateToRoute: navigateToRoute,
        activateMap: activateMap,
        openPlace: openPlace,
        openNotifications: openNotifications,
        openFunctionsPanel: openFunctionsPanel,
        setFunctionsPanelContent: setFunctionsPanelContent,
        closeFunctionsPanel: closeFunctionsPanel,
        canPop: page.canPop,
        isPublicEntityView: !page.covered && isPublicEntityView,
        pagesAbove: page.pagesAbove,
        child: child,
      );

  /// The shell as [context]'s page sees it, without listening for changes.
  static DesktopShellScope? read(BuildContext context) {
    final shell = context.getInheritedWidgetOfExactType<DesktopShellScope>();
    final page = context.getInheritedWidgetOfExactType<DesktopShellPage>();
    return page == null ? shell : shell?._forPage(page);
  }

  void setBackHandlerFor(Object identity, bool Function()? handler) =>
      onBackHandlerChanged?.call(identity, handler);

  static DesktopShellScope? of(BuildContext context) {
    final shell =
        context.dependOnInheritedWidgetOfExactType<DesktopShellScope>();
    final page = context.dependOnInheritedWidgetOfExactType<DesktopShellPage>();
    return page == null ? shell : shell?._forPage(page);
  }

  void pushSubScreen({
    required String title,
    required Widget child,
    List<Widget>? actions,
    Key? key,
  }) {
    pushScreen(
      DesktopSubScreen(
        key: key,
        title: title,
        actions: actions,
        child: child,
      ),
    );
  }

  void replaceSubScreen({
    required String title,
    required Widget child,
    List<Widget>? actions,
    Key? key,
  }) {
    final screen = DesktopSubScreen(
      key: key ?? UniqueKey(),
      title: title,
      actions: actions,
      child: child,
    );
    final replace = replaceScreen;
    if (replace == null) {
      final identity = currentScreenIdentity;
      if (identity != null && removeScreen?.call(identity) == true) {
        pushScreen(screen);
        return;
      }
      pushScreen(screen);
    } else {
      replace(screen);
    }
  }

  @override
  bool updateShouldNotify(DesktopShellScope oldWidget) {
    return canPop != oldWidget.canPop ||
        !identical(currentScreenIdentity, oldWidget.currentScreenIdentity) ||
        isPublicEntityView != oldWidget.isPublicEntityView;
  }
}

bool openInDesktopShell(
  BuildContext context, {
  required String title,
  required Widget child,
  List<Widget>? actions,
}) {
  final shellScope = DesktopShellScope.of(context);
  if (shellScope == null) return false;
  shellScope.pushSubScreen(title: title, child: child, actions: actions);
  return true;
}

Future<void> openInShell(
  BuildContext context, {
  required Widget page,
  required String title,
  Widget? phonePage,

  /// The phone detail already owns its island and Back affordance.
  bool phonePageOwnsIsland = false,
  bool replace = false,
}) async {
  final shellScope = DesktopShellScope.of(context);
  if (shellScope != null) {
    if (replace) {
      shellScope.replaceSubScreen(title: title, child: page);
    } else {
      shellScope.pushSubScreen(title: title, child: page);
    }
    return;
  }

  final routePage = _StandaloneShellRoute(
    title: title,
    page: page,
    phonePage: phonePage,
    phonePageOwnsIsland: phonePageOwnsIsland,
    place: _currentPhonePlace(context),
  );
  final route = MaterialPageRoute<void>(builder: (_) => routePage);
  if (replace) {
    await Navigator.of(context).pushReplacement(route);
    return;
  }
  await Navigator.of(context).push(route);
}

/// Keeps standalone detail routes in the native host for the current width.
/// Resizing can move one open detail between phone Back/island and desktop
/// shell presentation without pushing a second route or changing Navigator
/// history.
class _StandaloneShellRoute extends StatelessWidget {
  const _StandaloneShellRoute({
    required this.title,
    required this.page,
    required this.phonePage,
    required this.phonePageOwnsIsland,
    required this.place,
  });

  final String title;
  final Widget page;
  final Widget? phonePage;
  final bool phonePageOwnsIsland;
  final KubusPlace place;

  @override
  Widget build(BuildContext context) {
    final isDesktop =
        MediaQuery.sizeOf(context).width >= KubusIslandMetrics.uprightFrom;
    if (isDesktop) {
      return DesktopSubScreen(title: title, child: page);
    }
    return KubusPhoneDetailFrame(
      place: place,
      showIsland: !phonePageOwnsIsland,
      child: phonePage ?? page,
    );
  }
}

KubusPlace _currentPhonePlace(BuildContext context) {
  final index = context.read<MainTabProvider?>()?.currentIndex ?? 0;
  if (index < 0 || index >= KubusPlace.main.length) return KubusPlace.map;
  return KubusPlace.main[index];
}

void popDesktopShellAware(BuildContext context) {
  final shellScope = DesktopShellScope.of(context);
  if (shellScope?.canPop ?? false) {
    shellScope!.popScreen();
    return;
  }
  Navigator.of(context).maybePop();
}

enum DesktopFunctionsPanel {
  none,
  exploreNearby,
}

/// A wrapper for subscreen content that provides a back button and title bar
/// when displayed within the DesktopShellScope.
///
/// Usage:
/// ```dart
/// DesktopShellScope.of(context)?.pushScreen(
///   DesktopSubScreen(
///     title: 'My Gallery',
///     child: const MyGalleryContent(),
///   ),
/// );
/// ```
class DesktopSubScreen extends StatefulWidget {
  // One block inside the corner, then the square, its block and a title gap.
  static const _inset = KubusOffsetBlock.desktopDepth;
  static const _leadingGap = KubusOffsetBlock.desktopDepth + KubusSpace.s13;
  static const titleInset =
      _inset + KubusHeaderMetrics.actionHitArea + _leadingGap;

  final String title;
  final Widget child;
  final List<Widget>? actions;

  const DesktopSubScreen({
    super.key,
    required this.title,
    this.actions,
    required this.child,
  });

  @override
  State<DesktopSubScreen> createState() => _DesktopSubScreenState();
}

class _DesktopSubScreenState extends State<DesktopSubScreen> {
  bool Function()? _stepBack;

  void _back() {
    if (_stepBack?.call() != true) popDesktopShellAware(context);
  }

  @override
  Widget build(BuildContext context) {
    final page = widget.child;
    return KubusOverShell(
      place: page is DesktopPageHead ? page.desktopPlace : null,
      onBack: Navigator.canPop(context) ? _back : null,
      child: LayoutBuilder(
        builder: (context, constraints) =>
            _buildPage(context, constraints.maxWidth),
      ),
    );
  }

  Widget _buildPage(BuildContext context, double width) {
    final shell = DesktopShellScope.of(context);
    final backHandlerTarget = shell?.currentScreenIdentity ?? widget;
    final isPublicEntityView = shell?.isPublicEntityView ?? false;
    final pageContent = widget.child;
    // Keep stacked same-type pages' state tied to their own shell entry.
    final page = shell == null
        ? pageContent
        : KeyedSubtree(
            key: ObjectKey(backHandlerTarget),
            child: pageContent,
          );
    final owner = pageContent is DesktopPageHead
        ? pageContent.desktopHeadOwner(width)
        : DesktopHeadOwner.shell;
    final canPop = shell?.canPop ?? Navigator.canPop(context);
    final roles = KubusColorRoles.of(context);
    const inset = DesktopSubScreen._inset;
    const height = KubusHeaderMetrics.actionHitArea + 2 * inset;
    const trailing = KubusHeaderMetrics.appBarHorizontalPadding * 2;
    final ownBack =
        pageContent is DesktopPageHead && pageContent.ownsDesktopBack;
    final scope = KubusIslandScope.maybeOf(context);
    final back = canPop && !ownBack && !(scope?.railHasBack ?? false)
        ? KubusBackSquare(
            onPressed: _back,
            size: const Size.square(KubusHeaderMetrics.actionHitArea),
            depth: KubusOffsetBlock.desktopDepth,
          )
        : null;
    final strip = owner == DesktopHeadOwner.shell;
    // Under the rail a page without a head of its own gets the family's
    // rising title; its Back is the rail's.
    final titled = strip && (scope?.railHasBack ?? false);
    final corner = pageContent is DesktopStripCorner
        ? pageContent.desktopStripCorner(context)
        : null;
    final actions = [
      ...?widget.actions,
      if (corner != null && !titled) corner,
    ];
    // A page that reaches the left edge leaves the rail's room to its head too.
    final padding = EdgeInsetsDirectional.only(
      start: (back != null ? inset : trailing) + (scope?.uprightInset ?? 0),
      end: trailing,
    );
    final title = pageContent is DesktopStripTitle
        ? pageContent.desktopStripTitle(context)
        : widget.title;
    final overlay = !strip &&
        pageContent is DesktopPageHead &&
        pageContent.desktopBackOverCover;
    final controls = SizedBox(
      height: height,
      child: strip
          ? ColoredBox(
              color: roles.ground,
              child: KubusScreenHeaderBar(
                title: title,
                compact: true,
                minHeight: KubusHeaderMetrics.actionHitArea,
                titleStyle: KubusTextStyles.screenTitle,
                titleColor: roles.foreground,
                leading: back,
                leadingGap: DesktopSubScreen._leadingGap,
                actions: actions,
                padding: padding,
              ),
            )
          : Padding(
              padding: padding,
              child: Row(children: [
                if (back != null) back,
                const Spacer(),
                ...actions,
              ]),
            ),
    );
    final headed = strip || back != null || actions.isNotEmpty;
    Widget belowClock(Widget controls) =>
        SafeArea(left: false, right: false, bottom: false, child: controls);
    return DesktopPagePresentation._(
      owner: owner,
      isPublicEntityView: isPublicEntityView,
      onBack: canPop ? _back : null,
      backHandlerTarget: backHandlerTarget,
      onBackHandlerChanged: (handler) =>
          shell?.setBackHandlerFor(backHandlerTarget, handler),
      host: this,
      child: titled
          ? _TitledPage(
              title: title, actions: actions, corner: corner, child: page)
          : overlay
              ? Stack(fit: StackFit.expand, children: [
                  page,
                  Align(
                    alignment: Alignment.topCenter,
                    child: belowClock(controls),
                  ),
                ])
              : Column(children: [
                  if (headed)
                    ColoredBox(
                        color: roles.ground, child: belowClock(controls)),
                  Expanded(
                    child: MediaQuery.removePadding(
                      context: context,
                      removeTop: headed,
                      child: page,
                    ),
                  ),
                ]),
    );
  }
}

/// The rising title in columns two to four with the page from column five, or
/// over the page where twelve columns do not fit. The child keeps a finite
/// height and its own scrolling.
class _TitledPage extends StatelessWidget {
  const _TitledPage({
    required this.title,
    required this.actions,
    required this.child,
    this.corner,
  });

  final String title;
  final List<Widget> actions;
  final Widget? corner;
  final Widget child;

  @override
  Widget build(BuildContext context) => LayoutBuilder(builder: (context, box) {
        final media = MediaQuery.of(context);
        final scope = KubusIslandScope.maybeOf(context);
        final rail = scope?.uprightInset ?? 0;
        final wide = KubusGrid.forWidth(box.maxWidth).isDesktop;
        final left = wide ? 0.0 : rail;
        final grid = KubusGrid.forWidth(box.maxWidth - left);
        final heading = KubusSquareTitle(
          title: title,
          gutter: grid.isDesktop ? 0 : grid.gutter,
          underHighEnd: corner,
          besideHighEnd: actions.isEmpty
              ? null
              : Row(mainAxisSize: MainAxisSize.min, children: actions),
        );
        final bodyWidth =
            grid.isDesktop ? box.maxWidth - grid.readingX : grid.width;
        final body = MediaQuery(
          // The page starts below the clock already.
          data: media
              .removePadding(removeTop: true)
              .copyWith(size: Size(bodyWidth, media.size.height)),
          child: KeyedSubtree(
            key: const Key('titled_page_body'),
            // The room of the rail is left already.
            child: scope == null
                ? child
                : KubusIslandScope(
                    uprightInset: 0,
                    railHasBack: scope.railHasBack,
                    setRailStep: scope.setRailStep,
                    openPlaces: scope.openPlaces,
                    child: child,
                  ),
          ),
        );
        final top = media.padding.top + KubusFamilySquare.top;
        return KubusStatusGround(
            child: ColoredBox(
          color: KubusFamilyColors.of(context).ground,
          child: Padding(
            padding: EdgeInsets.only(left: left),
            child: Flex(
              direction: grid.isDesktop ? Axis.horizontal : Axis.vertical,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                SizedBox(
                  width: grid.isDesktop ? grid.readingX : null,
                  child: Padding(
                    padding: EdgeInsets.only(
                      top: top,
                      left: grid.isDesktop ? grid.titleX : 0,
                      right: grid.isDesktop ? grid.gap : 0,
                    ),
                    child: Align(
                      alignment: Alignment.topLeft,
                      heightFactor: grid.isDesktop ? null : 1,
                      child: heading,
                    ),
                  ),
                ),
                Expanded(
                  child: Padding(
                    padding: EdgeInsets.only(
                      top: grid.isDesktop ? top : 0,
                      right: grid.isDesktop ? KubusSpace.s21 : 0,
                    ),
                    child: body,
                  ),
                ),
              ],
            ),
          ),
        ));
      });
}
