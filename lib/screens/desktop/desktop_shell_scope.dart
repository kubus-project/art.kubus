import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../providers/main_tab_provider.dart';
import '../../l10n/app_localizations.dart';
import '../../widgets/navigation/kubus_island.dart';
import '../../widgets/navigation/kubus_phone_detail_frame.dart';
import '../../widgets/navigation/kubus_place.dart';

import '../../utils/design_tokens.dart';
import '../../utils/kubus_color_roles.dart';
import '../../utils/kubus_family_tokens.dart';
import '../../widgets/common/kubus_offset_block.dart';
import '../../widgets/common/kubus_screen_header.dart';
import '../../widgets/navigation/kubus_family_header.dart';
import '../../providers/public_entity_takeover_provider.dart';
import '../../services/share/share_deep_link_parser.dart';
import '../../services/share/share_types.dart';

/// Pages that draw their own heading implement this contract. Unmarked
/// content uses the strip. A canonical entry always retains the brand strip.
mixin DesktopPageHead on Widget {
  DesktopHeadOwner desktopHeadOwner(double availableWidth) =>
      DesktopHeadOwner.page;

  /// Only passive covers with a clear top-left corner can sit under Back.
  bool get desktopBackOverCover => false;

  /// A full-bleed page positions Back itself and consumes the host callback.
  bool get ownsDesktopBack => false;
}

enum DesktopHeadOwner { shell, page }

/// Shell-hosted pages whose title depends on live page state or locale.
abstract interface class DesktopStripTitle implements Widget {
  String desktopStripTitle(BuildContext context);
}

/// A standalone page has no presentation, even inside a desktop shell.
class DesktopPagePresentation extends InheritedWidget {
  const DesktopPagePresentation._({
    required this.owner,
    required this.isCanonicalPublicEntry,
    required this.onBack,
    required this.onBackHandlerChanged,
    required this.backHandlerTarget,
    required _DesktopSubScreenState host,
    required super.child,
  }) : _host = host;

  final DesktopHeadOwner owner;
  final bool isCanonicalPublicEntry;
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
      isCanonicalPublicEntry != oldWidget.isCanonicalPublicEntry ||
      onBack != oldWidget.onBack ||
      !identical(backHandlerTarget, oldWidget.backHandlerTarget);
}

/// Returns true only for the exact stable-ID canonical entity route that
/// seeded the public Flutter takeover. Ordinary in-app shares do not qualify.
bool matchesCanonicalPublicEntry({
  required PublicEntityTakeoverTarget? seededTarget,
  required ShareDeepLinkTarget requestedTarget,
}) {
  if (seededTarget == null) return false;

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

/// Resolves the first-frame mode for a public canonical entity route on both
/// desktop and compact Flutter navigation. Desktop shell state wins when
/// present; compact routes require the exact seeded type, stable ID and path.
bool isCanonicalPublicEntityEntry(
  BuildContext context, {
  required String type,
  required String id,
}) {
  final shellScope = DesktopShellScope.of(context);
  if (shellScope?.isCanonicalPublicEntry ?? false) return true;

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
  final bool isCanonicalPublicEntry;
  final VoidCallback? onOpenPublicEntryNavigation;

  const DesktopShellScope({
    super.key,
    required this.pushScreen,
    this.replaceScreen,
    this.pushScreenReturningIdentity,
    this.currentScreenIdentity,
    this.removeScreen,
    this.onBackHandlerChanged,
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
    this.isCanonicalPublicEntry = false,
    this.onOpenPublicEntryNavigation,
    required super.child,
  });

  void openPublicEntryNavigation() => onOpenPublicEntryNavigation?.call();

  void setBackHandlerFor(Object identity, bool Function()? handler) =>
      onBackHandlerChanged?.call(identity, handler);

  static DesktopShellScope? of(BuildContext context) {
    return context.dependOnInheritedWidgetOfExactType<DesktopShellScope>();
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
        isCanonicalPublicEntry != oldWidget.isCanonicalPublicEntry ||
        onOpenPublicEntryNavigation != oldWidget.onOpenPublicEntryNavigation;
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
  Widget build(BuildContext context) => LayoutBuilder(
        builder: (context, constraints) =>
            _buildPage(context, constraints.maxWidth),
      );

  Widget _buildPage(BuildContext context, double width) {
    final shell = DesktopShellScope.of(context);
    final backHandlerTarget = shell?.currentScreenIdentity ?? widget;
    final canonical = shell?.isCanonicalPublicEntry ?? false;
    final pageContent = widget.child;
    // Keep stacked same-type pages' state tied to their own shell entry.
    final page = shell == null
        ? pageContent
        : KeyedSubtree(
            key: ObjectKey(backHandlerTarget),
            child: pageContent,
          );
    final owner = !canonical && pageContent is DesktopPageHead
        ? pageContent.desktopHeadOwner(width)
        : DesktopHeadOwner.shell;
    final canPop = shell?.canPop ?? Navigator.canPop(context);
    final roles = KubusColorRoles.of(context);
    const inset = DesktopSubScreen._inset;
    const height = KubusHeaderMetrics.actionHitArea + 2 * inset;
    const trailing = KubusHeaderMetrics.appBarHorizontalPadding * 2;
    final ownBack = !canonical &&
        pageContent is DesktopPageHead &&
        pageContent.ownsDesktopBack;
    final back = canPop && !ownBack
        ? KubusBackSquare(
            onPressed: _back,
            size: const Size.square(KubusHeaderMetrics.actionHitArea),
            depth: KubusOffsetBlock.desktopDepth,
          )
        : null;
    final actions = [
      ...?widget.actions,
      if (canonical)
        IconButton(
          onPressed: shell?.openPublicEntryNavigation,
          icon: const Icon(Icons.menu),
          tooltip: AppLocalizations.of(context)?.commonMore,
        ),
    ];
    final padding = EdgeInsetsDirectional.only(
      start: canPop ? inset : trailing,
      end: trailing,
    );
    final strip = owner == DesktopHeadOwner.shell;
    final overlay = !strip &&
        pageContent is DesktopPageHead &&
        pageContent.desktopBackOverCover;
    final controls = SizedBox(
      height: height,
      child: strip
          ? ColoredBox(
              color: roles.ground,
              child: KubusScreenHeaderBar(
                title: canonical
                    ? 'art.kubus'
                    : pageContent is DesktopStripTitle
                        ? pageContent.desktopStripTitle(context)
                        : widget.title,
                brandTitle: canonical,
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
    return DesktopPagePresentation._(
      owner: owner,
      isCanonicalPublicEntry: canonical,
      onBack: canPop ? _back : null,
      backHandlerTarget: backHandlerTarget,
      onBackHandlerChanged: (handler) =>
          shell?.setBackHandlerFor(backHandlerTarget, handler),
      host: this,
      child: overlay
          ? Stack(fit: StackFit.expand, children: [
              page,
              Align(alignment: Alignment.topCenter, child: controls),
            ])
          : Column(children: [
              if (strip || back != null || actions.isNotEmpty) controls,
              Expanded(child: page),
            ]),
    );
  }
}
