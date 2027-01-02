import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../core/place_navigation.dart';
import '../l10n/app_localizations.dart';
import '../screens/desktop/desktop_shell_scope.dart';
import '../utils/kubus_family_tokens.dart';
import 'common/kubus_account_watch.dart';
import 'common/kubus_square_title.dart';
import 'detail/record_columns.dart';
import 'navigation/kubus_page.dart';
import 'navigation/kubus_island.dart';
import 'navigation/kubus_place.dart';
import 'states/kubus_product_states.dart';

/// The page of something that is gone (contract 5.1, ruling 27), composed as
/// the approved page of art.kubus.site: the word "Oops." in squares, the
/// owner's sentence and the way on. No retry: a removed page does not load on
/// a second try. "kubus" and "kubusu" are bold italic (contract 1.10).
///
/// On a wide page the words stand on the content line, beside the title word.
class PublicEntityNotFoundBody extends StatelessWidget {
  const PublicEntityNotFoundBody(
      {super.key,
      this.sentence,
      this.onOpenMap,
      this.onAccountChanged,
      this.showBack = true,
      this.reserveCompactRail = false,
      this.scrolls = true});

  /// Reads the record again, once for each change of account: it may be the
  /// new account's to see.
  final VoidCallback? onAccountChanged;

  /// Replaces the sentence under the heading, for a record that is gone or
  /// private.
  final String? sentence;

  /// Defaults to the map tab.
  final VoidCallback? onOpenMap;

  /// Off when a workspace or body host already provides Back.
  final bool showBack;

  /// The two bare shell states keep the compact rail clear here.
  final bool reserveCompactRail;

  /// Off when a real enclosing scroll view owns vertical movement.
  final bool scrolls;

  /// Inside the desktop shell there are no tabs to go back to: the shell
  /// opens the map itself.
  static void openMap(BuildContext context) {
    final shell = DesktopShellScope.of(context)?.openPlace;
    if (shell != null) {
      shell(KubusPlace.map);
    } else {
      unawaited(openPlaceOnPhone(context, KubusPlace.map));
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final words = PublicEntityNotFoundWords(
      sentence: sentence,
      onOpenMap: onOpenMap,
      // The rail's Back already leaves the page (R65).
      onBack: showBack &&
              !KubusIslandScope.railHasBackOf(context) &&
              DesktopShellScope.of(context) == null &&
              (Navigator.maybeOf(context)?.canPop() ?? false)
          ? () => unawaited(Navigator.of(context).maybePop())
          : null,
    );

    final page = Semantics(
      container: true,
      liveRegion: true,
      child: LayoutBuilder(
        builder: (context, constraints) {
          final window = MediaQuery.sizeOf(context).width;
          final grid = KubusGrid.forWidth(window);
          final width =
              constraints.maxWidth.isFinite ? constraints.maxWidth : window;
          final inShell = KubusIslandScope.maybeOf(context) != null;
          final compactInset = reserveCompactRail && !grid.isDesktop
              ? KubusIslandScope.maybeOf(context)?.uprightInset ?? 0.0
              : 0.0;
          final contentWidth = math.max(0, width - compactInset).toDouble();
          // What the rail takes already counts towards the grid's lines.
          final offset = -KubusIslandMetrics.pageShift(
            window: window,
            room: width,
            inShell: inShell,
          );
          final recordEdge = RecordColumns.readingEdgeOf(context, width: width);
          final placedByPage = KubusPage.contains(context);
          final beside = grid.isDesktop &&
              (width >= 900 || inShell && window >= KubusGrid.desktopFrom);

          Widget page;
          if (placedByPage) {
            page = Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                KubusSquareTitle(title: l10n.goneTitle),
                const SizedBox(height: KubusSpace.s8),
                ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 560),
                  child: words,
                ),
              ],
            );
          } else if (beside) {
            final titleStart =
                (grid.titleX - offset).clamp(KubusSpace.s21, window);
            final textStart = (recordEdge == null
                    ? grid.readingX - offset
                    : KubusGrid.outside(width) + recordEdge)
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
                  padding: EdgeInsetsDirectional.only(
                    start: recordEdge ?? KubusSpace.s21,
                    end: KubusSpace.s21,
                  ),
                  child: words,
                ),
              ],
            );
          }

          final placed = Align(
            alignment: Alignment.topCenter,
            child: Padding(
              padding: EdgeInsets.only(left: compactInset),
              child: SizedBox(width: contentWidth, child: page),
            ),
          );
          if (!scrolls) return placed;
          return SingleChildScrollView(
            padding: EdgeInsets.only(
              top: KubusSpace.s89,
              bottom: kubusStateScrollBottomClearance(
                context,
                minimum: KubusSpace.s34,
              ),
            ),
            child: placed,
          );
        },
      ),
    );
    final reread = onAccountChanged;
    return KubusAccountWatch(
      onChanged: reread == null ? null : (_, __) => reread(),
      child: page,
    );
  }
}

/// The heading, the sentence and the way on of a record that is gone.
class PublicEntityNotFoundWords extends StatelessWidget {
  const PublicEntityNotFoundWords({
    super.key,
    this.sentence,
    this.onOpenMap,
    this.onBack,
  });

  final String? sentence;
  final VoidCallback? onOpenMap;

  /// Offered beside the map where nothing else on the page leads back.
  final VoidCallback? onBack;

  static final RegExp _brandWord = RegExp(
    r'\bkubus(?:u)?\b',
    caseSensitive: false,
  );

  /// The message as spans: the brand word in bold italic, the rest plain.
  static TextSpan messageSpan(String text, TextStyle style) {
    final spans = <InlineSpan>[];
    var cursor = 0;
    for (final match in _brandWord.allMatches(text)) {
      if (match.start > cursor) {
        spans.add(TextSpan(text: text.substring(cursor, match.start)));
      }
      spans.add(
        TextSpan(
          text: match.group(0),
          style: const TextStyle(
            fontWeight: FontWeight.w800,
            fontStyle: FontStyle.italic,
          ),
        ),
      );
      cursor = match.end;
    }
    if (cursor < text.length) {
      spans.add(TextSpan(text: text.substring(cursor)));
    }
    return TextSpan(style: style, children: spans);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final type = KubusFamilyType.of(context);
    // The approved message is a heading and the sentence after it.
    final message = l10n.publicEntityNotFoundMessage;
    final cut = message.indexOf('. ') + 1;
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Semantics(
          header: true,
          headingLevel: 2,
          child: Text.rich(
            messageSpan(message.substring(0, cut), type.heading),
          ),
        ),
        const SizedBox(height: KubusSpace.s8),
        Text.rich(
          messageSpan(sentence ?? message.substring(cut + 1), type.lede),
        ),
        const SizedBox(height: KubusSpace.s34),
        Wrap(
          spacing: KubusSpace.s13,
          runSpacing: KubusSpace.s8,
          children: [
            KubusStateAction(
              label: l10n.commonOpenMap,
              onPressed:
                  onOpenMap ?? () => PublicEntityNotFoundBody.openMap(context),
            ),
            if (onBack case final back?)
              KubusStateAction(
                label: l10n.commonBack,
                primary: false,
                onPressed: back,
              ),
          ],
        ),
      ],
    );
  }
}
