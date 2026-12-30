import 'dart:async';

import 'package:flutter/material.dart';

import '../../core/place_navigation.dart';
import '../../l10n/app_localizations.dart';
import '../../screens/desktop/desktop_shell_registry.dart';
import '../../screens/desktop/desktop_shell_scope.dart';
import '../../utils/kubus_family_tokens.dart';
import '../common/kubus_square_button.dart';
import '../common/kubus_square_title.dart';
import '../navigation/kubus_island.dart';
import '../navigation/kubus_place.dart';

/// A profile that is missing, private or deleted (R60.2): the slanted "Oops."
/// page with the way to the map. No Retry. The page around it has the one Back.
///
/// MERGE: the shared parts lane draws this page as `PublicEntityNotFoundBody`;
/// then [build] is that one widget, with this sentence and [_openMap].
class ProfileGoneBody extends StatelessWidget {
  const ProfileGoneBody({super.key});

  void _openMap(BuildContext context) {
    final shell = DesktopShellScope.of(context)?.openPlace;
    if (shell != null) return shell(KubusPlace.map);
    // An overlay or a page over the shell stands outside its scope.
    final under = DesktopShellRegistry.instance.context;
    if (under != null && DesktopShellScope.of(under)?.openPlace != null) {
      unawaited(_openMapInShell(under));
      return;
    }
    unawaited(openPlaceOnPhone(context, KubusPlace.map));
  }

  static Future<void> _openMapInShell(BuildContext shell) async {
    final left =
        await leavePagesOver(shell, () => unawaited(_openMapInShell(shell)));
    if (!left || !shell.mounted) return;
    DesktopShellScope.of(shell)?.openPlace?.call(KubusPlace.map);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final type = KubusFamilyType.of(context);
    final message = l10n.publicEntityNotFoundMessage;
    final heading = message.substring(0, message.indexOf('. ') + 1);
    final words = Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // "kubus" and "kubusu" are bold italic (contract 1.10).
        Semantics(
          header: true,
          headingLevel: 2,
          child: Text.rich(_brand(heading, type.heading)),
        ),
        const SizedBox(height: KubusSpace.s8),
        Text(l10n.activationActionTargetUnavailableToast, style: type.lede),
        const SizedBox(height: KubusSpace.s34),
        KubusSquareButton(
          label: l10n.commonOpenMap,
          onPressed: () => _openMap(context),
        ),
      ],
    );

    return Semantics(
      container: true,
      liveRegion: true,
      child: LayoutBuilder(
        builder: (context, constraints) {
          final window = MediaQuery.sizeOf(context).width;
          final grid = KubusGrid.forWidth(window);
          final width =
              constraints.maxWidth.isFinite ? constraints.maxWidth : window;
          final inShell = KubusIslandScope.maybeOf(context) != null;
          // What the rail takes already counts towards the grid's lines.
          final offset = -KubusIslandMetrics.pageShift(
            window: window,
            room: width,
            inShell: inShell,
          );
          final Widget page;
          if (grid.isDesktop &&
              (width >= 900 || inShell && window >= KubusGrid.desktopFrom)) {
            final titleStart =
                (grid.titleX - offset).clamp(KubusSpace.s21, window);
            final textStart = (grid.readingX - offset)
                .clamp(titleStart + KubusSpace.s21, window);
            page = Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                SizedBox(width: titleStart),
                SizedBox(
                  width: textStart - titleStart,
                  child: KubusSquareTitle(title: l10n.goneTitle),
                ),
                Expanded(
                  child: Padding(
                    padding: const EdgeInsets.only(right: KubusSpace.s34),
                    child: Align(
                      alignment: Alignment.topLeft,
                      child: ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: 560),
                        child: words,
                      ),
                    ),
                  ),
                ),
              ],
            );
          } else {
            page = Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                KubusSquareTitle(
                  title: l10n.goneTitle,
                  gutter: KubusSpace.s21,
                ),
                Padding(
                  padding:
                      const EdgeInsets.symmetric(horizontal: KubusSpace.s21),
                  child: words,
                ),
              ],
            );
          }
          return Align(
            alignment: Alignment.topCenter,
            child: SingleChildScrollView(
              padding: const EdgeInsets.only(
                top: KubusSpace.s34,
                bottom: KubusSpace.s34,
              ),
              child: SizedBox(width: width, child: page),
            ),
          );
        },
      ),
    );
  }

  static TextSpan _brand(String text, TextStyle style) {
    final spans = <InlineSpan>[];
    var cursor = 0;
    for (final match in RegExp(r'\bkubus(?:u)?\b').allMatches(text)) {
      spans.add(TextSpan(text: text.substring(cursor, match.start)));
      spans.add(TextSpan(
        text: match.group(0),
        style: const TextStyle(
          fontWeight: FontWeight.w700,
          fontStyle: FontStyle.italic,
        ),
      ));
      cursor = match.end;
    }
    spans.add(TextSpan(text: text.substring(cursor)));
    return TextSpan(style: style, children: spans);
  }
}
