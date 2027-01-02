import 'dart:async';

import 'package:flutter/material.dart';

import '../../l10n/app_localizations.dart';
import '../../utils/kubus_family_tokens.dart';
import '../auth_entry_controls.dart';
import '../common/kubus_icon.dart';
import '../common/kubus_square_title.dart';
import '../navigation/kubus_page.dart';
import '../navigation/kubus_page_corners.dart';
import '../navigation/kubus_place.dart';
import '../../screens/security/two_step_codes_view.dart';
import 'two_step_cube_wall.dart';

class PasswordCooldown {
  PasswordCooldown({
    required bool Function() isMounted,
    required void Function(VoidCallback update) updateState,
  })  : _isMounted = isMounted,
        _updateState = updateState;

  final bool Function() _isMounted;
  final void Function(VoidCallback update) _updateState;
  DateTime? _noticeAt;
  DateTime? _until;
  Timer? _timer;

  DateTime? get noticeAt => _noticeAt;
  bool get isActive => _until != null && _until!.isAfter(DateTime.now());

  void setDeadline(DateTime? eligibleAt) {
    _timer?.cancel();
    _timer = null;
    _noticeAt = eligibleAt?.toLocal();
    final local = _noticeAt;
    if (local == null || !local.isAfter(DateTime.now())) {
      _until = null;
      return;
    }
    _until = local;
    _timer = Timer(local.difference(DateTime.now()), () {
      if (!_isMounted()) return;
      _updateState(() {
        _until = null;
        _timer = null;
      });
    });
  }

  void clear() {
    _noticeAt = null;
    _until = null;
    _timer?.cancel();
    _timer = null;
  }

  void dispose() => _timer?.cancel();
}

void finishTwoStepCodeEntry(
  BuildContext context,
  VoidCallback clearCodes,
) {
  clearCodes();
  WidgetsBinding.instance.addPostFrameCallback((_) {
    if (context.mounted) Navigator.of(context).pop(true);
  });
}

/// A page of account entry, composed as the family's sign-in page: the square
/// word, one column of at most 400, Back on the gutter, and on desktop a
/// drawing beside them.
class TwoStepEntryPage extends StatefulWidget {
  const TwoStepEntryPage({
    super.key,
    required this.title,
    required this.onBack,
    required this.children,
    this.solved = false,
  })  : _withCodes = false,
        step = 0,
        busy = false,
        codes = null,
        share = null,
        onCodesDone = null;

  const TwoStepEntryPage.withCodes({
    super.key,
    required this.title,
    required this.onBack,
    required this.children,
    required this.busy,
    required this.codes,
    required this.onCodesDone,
    this.share,
    this.step = 0,
    this.solved = false,
  }) : _withCodes = true;

  /// The part of the task on screen; a new one opens at its top.
  final int step;

  /// The code was accepted: the drawing's cube takes its place.
  final bool solved;

  final bool _withCodes;
  final bool busy;
  final List<String>? codes;
  final Future<void> Function(String)? share;
  final VoidCallback? onCodesDone;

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
  final _codesView = GlobalKey<TwoStepCodesViewState>();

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

  VoidCallback get _back {
    if (!widget._withCodes) return widget.onBack;
    if (widget.busy) return () {};
    if (widget.codes != null) {
      return () => unawaited(_codesView.currentState?.leave());
    }
    return widget.onBack;
  }

  @override
  Widget build(BuildContext context) {
    final children = widget._withCodes && widget.codes != null
        ? <Widget>[
            TwoStepCodesView(
              key: _codesView,
              codes: widget.codes!,
              share: widget.share,
              onDone: widget.onCodesDone!,
            ),
          ]
        : widget.children;
    final page = LayoutBuilder(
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
              children: children,
            ),
          ),
        );
        if (!grid.isDesktop) {
          return KubusPage(
            title: widget.title,
            place: KubusPlace.home,
            controller: _scroll,
            island: false,
            onBack: _back,
            // Language and theme, for pages a signed-out person can reach.
            actions: widget._withCodes
                ? null
                : const AuthEntryControls(compact: true),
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
            child: KubusPageCorners(
              page: SingleChildScrollView(
                controller: _scroll,
                padding: EdgeInsets.fromLTRB(outside + grid.gutter,
                    KubusSpace.s144, outside + grid.gutter, KubusSpace.s55),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    SizedBox(
                      width: grid.span(4),
                      child: Padding(
                        padding: const EdgeInsets.only(top: KubusSpace.s34),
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
              corners: [
                PositionedDirectional(
                  start: outside + grid.gutter - 12,
                  top: KubusSpace.s21,
                  child: IconButton(
                    key: const Key('page_back'),
                    tooltip: AppLocalizations.of(context)!.commonBack,
                    onPressed: _back,
                    icon: KubusIcon(KubusGlyph.back, color: colors.ink),
                  ),
                ),
                if (!widget._withCodes)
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
    if (!widget._withCodes) return page;
    return PopScope(
      canPop: !widget.busy && widget.codes == null,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop && widget.codes != null) {
          unawaited(_codesView.currentState?.leave());
        }
      },
      child: page,
    );
  }
}
