import 'package:flutter/material.dart';

import '../../l10n/app_localizations.dart';
import '../../utils/kubus_family_tokens.dart';
import '../auth_entry_controls.dart';
import '../common/kubus_icon.dart';
import '../common/kubus_square_title.dart';
import '../navigation/kubus_page.dart';
import '../navigation/kubus_place.dart';
import 'two_step_cube_wall.dart';

/// A page of account entry, composed as the family's sign-in page: the square
/// word, one column of at most 400, Back on the gutter, and on desktop a
/// drawing beside them.
///
/// It is the same frame as the redrawn `AuthEntryShell` and can give way to it
/// once that is in this branch.
class TwoStepEntryPage extends StatefulWidget {
  const TwoStepEntryPage({
    super.key,
    required this.title,
    required this.onBack,
    required this.children,
    this.entryControls = true,
    this.step = 0,
    this.solved = false,
  });

  /// The part of the task on screen; a new one opens at its top.
  final int step;

  /// The code was accepted: the drawing's cube takes its place.
  final bool solved;

  /// Language and theme, for pages a signed-out person can reach.
  final bool entryControls;

  static const double formWidth = 400;

  /// The plain word; the square title adds the stop.
  final String title;
  final VoidCallback onBack;
  final List<Widget> children;

  @override
  State<TwoStepEntryPage> createState() => _TwoStepEntryPageState();
}

class _TwoStepEntryPageState extends State<TwoStepEntryPage> {
  final _scroll = ScrollController();
  final _form = GlobalKey();

  @override
  void didUpdateWidget(TwoStepEntryPage old) {
    super.didUpdateWidget(old);
    if (widget.step == old.step) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && _scroll.hasClients) _scroll.jumpTo(0);
    });
  }

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => LayoutBuilder(
        builder: (context, constraints) {
          final grid = KubusGrid.forWidth(constraints.maxWidth);
          final theme = Theme.of(context);
          final colors = KubusFamilyColors.of(context);
          final column = KeyedSubtree(
            key: _form,
            child: Theme(
              data: theme.copyWith(
                // Links start on the column's edge; the target stays 48.
                textButtonTheme: TextButtonThemeData(
                  style: TextButton.styleFrom(
                    padding: EdgeInsets.zero,
                    minimumSize: const Size(48, 48),
                    textStyle: KubusFamilyType.of(context)
                        .link
                        .copyWith(decoration: TextDecoration.underline),
                  ).merge(theme.textButtonTheme.style),
                ),
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: widget.children,
              ),
            ),
          );
          if (!grid.isDesktop) {
            return KubusPage(
              title: widget.title,
              place: KubusPlace.home,
              controller: _scroll,
              island: false,
              onBack: widget.onBack,
              actions: widget.entryControls
                  ? const AuthEntryControls(compact: true)
                  : null,
              slivers: [
                SliverToBoxAdapter(
                  child: Align(
                    alignment: AlignmentDirectional.topStart,
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(
                          maxWidth: TwoStepEntryPage.formWidth),
                      child: column,
                    ),
                  ),
                ),
              ],
            );
          }
          // Back and the controls stand on the centred page, as its words do.
          final outside = KubusGrid.outside(constraints.maxWidth);
          return Scaffold(
            backgroundColor: colors.ground,
            body: SafeArea(
              child: Stack(
                children: [
                  Positioned.fill(
                    child: SingleChildScrollView(
                      controller: _scroll,
                      padding: EdgeInsets.fromLTRB(
                          outside + grid.gutter,
                          KubusSpace.s144,
                          outside + grid.gutter,
                          KubusSpace.s55),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          SizedBox(
                            width: grid.span(4),
                            child: Padding(
                              padding:
                                  const EdgeInsets.only(top: KubusSpace.s34),
                              child: KubusSquareTitle(
                                title: widget.title,
                                square: 13,
                                maxWidth: grid.span(4),
                              ),
                            ),
                          ),
                          SizedBox(width: grid.gap),
                          SizedBox(width: grid.span(4), child: column),
                          SizedBox(width: grid.gap),
                          SizedBox(
                            width: grid.span(4),
                            height: 610,
                            child: TwoStepCubeWall(solved: widget.solved),
                          ),
                        ],
                      ),
                    ),
                  ),
                  PositionedDirectional(
                    start: outside + grid.gutter - KubusSpace.s13,
                    top: KubusSpace.s21,
                    child: IconButton(
                      key: const Key('page_back'),
                      tooltip: AppLocalizations.of(context)!.commonBack,
                      onPressed: widget.onBack,
                      icon: KubusIcon(KubusGlyph.back, color: colors.ink),
                    ),
                  ),
                  if (widget.entryControls)
                    PositionedDirectional(
                      end: outside + grid.gutter,
                      top: KubusSpace.s21,
                      child: const AuthEntryControls(),
                    ),
                ],
              ),
            ),
          );
        },
      );
}
