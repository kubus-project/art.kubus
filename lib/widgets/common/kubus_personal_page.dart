import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../providers/main_tab_provider.dart';
import '../../screens/desktop/desktop_shell_scope.dart';
import '../../utils/kubus_family_tokens.dart';
import '../../utils/restoring_scroll_controller.dart';
import '../navigation/kubus_page.dart';
import '../navigation/kubus_place.dart';

/// The width of a personal list: a name and what belongs to it, on one glance.
const double _readingWidth = 610;

/// One of the viewer's own pages: the word, then the reading column. Inside the
/// desktop shell ([embedded]) the shell draws the word and Back.
class KubusPersonalPage extends StatelessWidget {
  const KubusPersonalPage({
    super.key,
    required this.title,
    required this.place,
    required this.embedded,
    required this.children,
    this.desktopContent,
    this.onRefresh,
  });

  final String title;
  final KubusPlace place;
  final bool embedded;
  final List<Widget> children;

  /// A wide counterpart for record-like desktop layouts. The existing column
  /// remains the phone and narrow-window implementation.
  final Widget? desktopContent;
  final Future<void> Function()? onRefresh;

  @override
  Widget build(BuildContext context) {
    final desktop = KubusGrid.of(context).isDesktop;
    final column = desktop && desktopContent != null
        ? desktopContent!
        : Align(
            alignment: Alignment.topLeft,
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: _readingWidth),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: children,
              ),
            ),
          );
    if (!embedded) {
      return KubusPage(
        title: title,
        place: place,
        onRefresh: onRefresh,
        slivers: [SliverToBoxAdapter(child: column)],
      );
    }
    // Under the shell's title the column already stands on the content line, and
    // the page is handed only the width beside it: ask the window, not the page.
    final view = View.of(context);
    final titled =
        context.findAncestorWidgetOfExactType<DesktopSubScreen>() != null &&
            view.physicalSize.width / view.devicePixelRatio >=
                KubusGrid.desktopFrom;
    final wide =
        titled || MediaQuery.sizeOf(context).width >= KubusGrid.desktopFrom;
    final body = wide && desktopContent != null ? desktopContent! : column;
    Widget list = KeepsPlace(
        place: 'personal:$title',
        builder: (controller) => ListView(
              controller: controller,
              physics: const AlwaysScrollableScrollPhysics(),
              // Beside the standing title the list begins at the page's margin, but what
              // scrolls away leaves at the window's edge, as on every other page.
              clipBehavior: titled ? Clip.none : Clip.hardEdge,
              padding: EdgeInsets.fromLTRB(
                wide ? 0 : KubusSpace.s21,
                wide ? 0 : KubusSpace.s21,
                KubusSpace.s21,
                KubusSpace.s89,
              ),
              children: [body],
            ));
    if (onRefresh case final refresh?) {
      list = RefreshIndicator(onRefresh: refresh, child: list);
    }
    return Material(color: KubusFamilyColors.of(context).ground, child: list);
  }
}

/// Sends the viewer to the map, the most direct way to find something. Desktop
/// uses the shell route; a phone switches the main tab.
void openMapDiscovery(BuildContext context) {
  final shell = DesktopShellScope.of(context);
  if (shell != null) {
    shell.navigateToRoute('/explore');
    return;
  }
  try {
    context.read<MainTabProvider>().setIndex(0);
  } catch (_) {
    // The root route still opens if the tab provider is absent.
  }
  Navigator.of(context).popUntil((route) => route.isFirst);
}

/// Opens Community, where the people one works with are found.
void openCommunityDiscovery(BuildContext context) {
  final shell = DesktopShellScope.of(context);
  if (shell != null) {
    shell.navigateToRoute('/community');
    return;
  }
  try {
    context.read<MainTabProvider>().setIndex(2);
  } catch (_) {
    // The root route still opens if the tab provider is absent.
  }
  Navigator.of(context).popUntil((route) => route.isFirst);
}
