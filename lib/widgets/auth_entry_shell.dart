import 'dart:math' as math;

import 'package:art_kubus/widgets/common/kubus_family_brand.dart';
import 'package:art_kubus/utils/keyboard_inset_resolver.dart';
import 'package:art_kubus/utils/kubus_family_tokens.dart';
import 'package:art_kubus/widgets/auth_entry_controls.dart';
import 'package:art_kubus/widgets/analytics_consent_prompt.dart';
import 'package:art_kubus/widgets/common/kubus_icon.dart';
import 'package:art_kubus/widgets/common/kubus_square_title.dart';
import 'package:art_kubus/widgets/common/programme_cover_fallback.dart';
import 'package:art_kubus/l10n/app_localizations.dart';
import 'package:art_kubus/widgets/navigation/kubus_page.dart';
import 'package:art_kubus/widgets/navigation/kubus_page_corners.dart';
import 'package:art_kubus/widgets/navigation/kubus_place.dart';
import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:provider/provider.dart';

import '../providers/security_gate_provider.dart';

/// The one frame of account entry (sign-in, register, verify, forgot, reset,
/// secure account): the family page on flat ground, one heading, one Back, and
/// one column of at most [formWidth] holding the form.
/// The one drawing beside a desktop form, fixed for each page.
enum AuthDrawing { frames, bunting, work1, work2, work3 }

/// A form inside another page with the one line that leads to the other form.
class AuthOtherForm extends StatelessWidget {
  const AuthOtherForm({
    super.key,
    required this.form,
    required this.label,
    required this.onPressed,
  });

  final Widget form;
  final String label;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) => Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          form,
          const SizedBox(height: KubusSpace.s21),
          _AuthTextLink(label: label, onPressed: onPressed),
        ],
      );
}

/// From the e-mail form of a page inside another back to all ways to sign in.
class AuthOtherWays extends StatelessWidget {
  const AuthOtherWays({super.key, required this.onPressed});

  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) => _AuthTextLink(
        label: AppLocalizations.of(context)!.authShowOtherOptions,
        onPressed: onPressed,
      );
}

/// Words in a link start on the column's edge; the target stays 48.
class _AuthTextLink extends StatelessWidget {
  const _AuthTextLink({required this.label, required this.onPressed});

  final String label;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) => Align(
        alignment: AlignmentDirectional.centerStart,
        child: TextButton(
          style: TextButton.styleFrom(
            padding: EdgeInsets.zero,
            minimumSize: const Size(48, 48),
            alignment: AlignmentDirectional.centerStart,
          ).merge(authTextActionStyle(context,
              text: KubusFamilyType.of(context).link)),
          onPressed: onPressed,
          child: Text(label),
        ),
      );
}

class AuthEntryShell extends StatefulWidget {
  const AuthEntryShell({
    super.key,
    required this.title,
    required this.form,
    required this.onBack,
    this.lead,
    this.footer = const <Widget>[],
    this.drawing = AuthDrawing.frames,
    this.controls = true,
    this.announceLead = false,
    this.backHeld = false,
  });

  /// A request is out: Back stands, greyed, and does nothing.
  final bool backHeld;

  /// True when the lead is news: it is said aloud as it arrives.
  final bool announceLead;

  final AuthDrawing drawing;

  static const double formWidth = 400;

  /// The desktop page stops widening here and stands in the middle.
  static const double desktopWidth = 1440;

  /// The plain word; the family title adds the stop.
  final String title;

  /// What happens next, in one or two sentences. Put away while the keyboard
  /// is up, so the first field stays above it.
  final String? lead;
  final Widget form;
  final VoidCallback? onBack;

  /// Language and theme, top right.
  final bool controls;

  /// The ways elsewhere, under the form.
  final List<Widget> footer;

  /// Back for a page that may be the first one in its window (an emailed
  /// link, a typed address): the page below, else [otherwise].
  static void back(BuildContext context, VoidCallback otherwise) {
    final navigator = Navigator.of(context);
    if (navigator.canPop()) {
      navigator.pop();
    } else {
      otherwise();
    }
  }

  /// Replaces this page's own route. A recovery page opened over it stays on
  /// top while the answer takes the page's place underneath.
  static void replaceWith(
    BuildContext context,
    Widget answer, {
    required RouteSettings settings,
  }) {
    final own = ModalRoute.of(context);
    final route = MaterialPageRoute<void>(
      builder: (_) => answer,
      settings: settings,
    );
    final navigator = Navigator.of(context);
    if (own == null || own.isCurrent) {
      navigator.pushReplacement(route);
    } else {
      navigator.replace<void>(oldRoute: own, newRoute: route);
    }
  }

  /// Returns to sign-in without removing the page beneath a sign-in opened
  /// above the lock. Ordinary signed-out routes still start a fresh stack.
  static void returnToSignIn(BuildContext context, {Object? arguments}) {
    final navigator = Navigator.of(context);
    final gate = context.read<SecurityGateProvider?>();
    if (gate != null && gate.isSigningInFromLock) {
      gate.returnToSignInFromLock(navigator, arguments: arguments);
      return;
    }
    navigator.pushNamedAndRemoveUntil(
      '/sign-in',
      (_) => false,
      arguments: arguments,
    );
  }

  @override
  State<AuthEntryShell> createState() => _AuthEntryShellState();
}

class _AuthEntryShellState extends State<AuthEntryShell> {
  // The column changes parents at 1024 and must keep what it is doing.
  final _column = GlobalKey();

  @override
  Widget build(BuildContext context) => LayoutBuilder(
        builder: (context, constraints) {
          final grid = KubusGrid.forWidth(constraints.maxWidth);
          return grid.isDesktop
              ? _desktop(
                  context,
                  KubusGrid.forWidth(math.min(
                      constraints.maxWidth, AuthEntryShell.desktopWidth)),
                  math.max(KubusSpace.s144, (constraints.maxHeight - 720) / 2),
                )
              : KubusPage(
                  title: widget.title,
                  place: KubusPlace.home,
                  island: false,
                  onBack: widget.onBack,
                  showBack: widget.onBack != null,
                  backHeld: widget.backHeld,
                  actions: widget.controls ? const AuthEntryControls() : null,
                  slivers: [
                    SliverToBoxAdapter(
                      child: Align(
                        alignment: AlignmentDirectional.topStart,
                        child: ConstrainedBox(
                          constraints: const BoxConstraints(
                              maxWidth: AuthEntryShell.formWidth),
                          child: _content(context, desktop: false),
                        ),
                      ),
                    ),
                  ],
                );
        },
      );

  /// Title in columns 1 to 4, the form in 5 to 8, one drawing in 9 to 12.
  Widget _desktop(BuildContext context, KubusGrid grid, double top) {
    final colors = KubusFamilyColors.of(context);
    // Back and the controls stand on the centred page, as its words do.
    final outside = KubusGrid.outside(MediaQuery.sizeOf(context).width);
    // One rule for every word: its stop, the high end, stands on the middle of
    // the reading column's first line, so the word rises into the sentence.
    final lede = KubusFamilyType.of(context).lede;
    final line =
        MediaQuery.textScalerOf(context).scale(lede.fontSize!) * lede.height!;
    final ramp = KubusSquareTitle.rampOf(
      context,
      widget.title,
      slant: KubusSlant.rising,
      room: grid.span(4),
      square: 13,
    );
    final lift =
        ramp == null ? 0.0 : line / 2 - ramp.overshoot - ramp.stopMiddle;
    return Scaffold(
      backgroundColor: colors.ground,
      body: SafeArea(
        child: KubusPageCorners(
          page: SingleChildScrollView(
            padding: EdgeInsets.only(top: top, bottom: KubusSpace.s55),
            child: Center(
                child: SizedBox(
              width: grid.width,
              child: Padding(
                padding: EdgeInsets.symmetric(horizontal: grid.gutter),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    SizedBox(
                      width: grid.span(4),
                      child: Transform.translate(
                        offset: Offset(0, lift),
                        child: KubusSquareTitle(
                          title: widget.title,
                          square: 13,
                          maxWidth: grid.span(4),
                        ),
                      ),
                    ),
                    SizedBox(width: grid.gap),
                    SizedBox(
                      width: grid.span(4),
                      child: _content(context, desktop: true),
                    ),
                    SizedBox(width: grid.gap),
                    SizedBox(
                      width: grid.span(4),
                      height: 610,
                      child: _Drawing(widget.drawing),
                    ),
                  ],
                ),
              ),
            )),
          ),
          corners: [
            if (widget.onBack != null)
              PositionedDirectional(
                start: outside + grid.gutter - 12,
                top: KubusSpace.s21,
                child: IconButton(
                  key: const Key('page_back'),
                  tooltip: AppLocalizations.of(context)!.commonBack,
                  onPressed: widget.backHeld ? null : widget.onBack,
                  icon: KubusIcon(KubusGlyph.back,
                      color: widget.backHeld ? colors.secondary : colors.ink),
                ),
              ),
            if (widget.controls)
              PositionedDirectional(
                end: outside + grid.gutter,
                top: KubusSpace.s21,
                child: const AuthEntryControls(),
              ),
          ],
        ),
      ),
    );
  }

  Widget _content(BuildContext context, {required bool desktop}) {
    final keyboard = KeyboardInsetResolver.isKeyboardVisible(context);
    final type = KubusFamilyType.of(context);
    final reduceMotion = MediaQuery.disableAnimationsOf(context);
    final theme = Theme.of(context);
    final muted = TextStyle(color: KubusFamilyColors.of(context).secondary);
    // Words in a link start on the column's edge; the target stays 44.
    final links = TextButton.styleFrom(
      padding: EdgeInsets.zero,
      minimumSize: const Size(48, 48),
      alignment: AlignmentDirectional.centerStart,
    ).merge(theme.textButtonTheme.style).copyWith(
          foregroundColor:
              authTextActionStyle(context, text: type.link).foregroundColor,
          textStyle: authTextActionStyle(context, text: type.link).textStyle,
        );
    final flat = theme.copyWith(
      textTheme: theme.textTheme.copyWith(
        bodyLarge: theme.textTheme.bodyLarge?.copyWith(fontSize: 17),
      ),
      inputDecorationTheme: theme.inputDecorationTheme.copyWith(
        labelStyle: muted.copyWith(fontSize: 17),
        floatingLabelStyle: muted.copyWith(fontSize: 20),
        helperStyle: muted.copyWith(fontSize: 15),
        errorStyle: TextStyle(fontSize: 15, color: theme.colorScheme.error),
        errorMaxLines: 3,
      ),
      textButtonTheme: TextButtonThemeData(style: links),
    );
    final column = Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if ((widget.lead ?? '').isNotEmpty && !keyboard) ...[
          Semantics(
            liveRegion: widget.announceLead,
            child: KubusFamilyBrandText(widget.lead!,
                style: desktop ? type.lede : type.body),
          ),
          const SizedBox(height: KubusSpace.s21),
        ],
        // Keyed: it stays the same form when its neighbours leave for the
        // keyboard.
        KeyedSubtree(
          key: const ValueKey('auth_entry_form'),
          child: widget.form,
        ),
        if (widget.footer.isNotEmpty && !keyboard) ...[
          const SizedBox(height: KubusSpace.s34),
          for (final item in widget.footer)
            Align(alignment: AlignmentDirectional.centerStart, child: item),
          if (AnalyticsConsentQuestionShown.isShowing(context))
            SizedBox(
              key: const ValueKey<String>('auth-entry-consent-reserve'),
              height: AnalyticsConsentQuestionShown.reservedHeightOf(context),
            ),
        ],
      ],
    );

    return Theme(
      key: _column,
      data: flat,
      // Arriving content rises once; with reduced motion it is there.
      child: TweenAnimationBuilder<double>(
        tween: Tween<double>(begin: reduceMotion ? 0 : 1, end: 0),
        duration:
            reduceMotion ? Duration.zero : const Duration(milliseconds: 180),
        curve: Curves.easeOut,
        builder: (context, t, child) => Transform.translate(
          offset: Offset(0, t * KubusSpace.s8),
          child: child,
        ),
        child: column,
      ),
    );
  }
}

class _Drawing extends StatelessWidget {
  const _Drawing(this.drawing);

  final AuthDrawing drawing;

  @override
  Widget build(BuildContext context) {
    final work = switch (drawing) {
      AuthDrawing.frames => null,
      AuthDrawing.bunting => null,
      AuthDrawing.work1 => 1,
      AuthDrawing.work2 => 2,
      AuthDrawing.work3 => 3,
    };
    if (work == null) {
      return ProgrammeCoverFallback(
        kind: drawing == AuthDrawing.bunting
            ? ProgrammeCoverKind.event
            : ProgrammeCoverKind.exhibition,
        wide: true,
      );
    }
    final theme =
        Theme.of(context).brightness == Brightness.dark ? 'dark' : 'light';
    final asset = 'assets/programme_covers/artwork-$work-gallery-$theme.svg';
    return SvgPicture.asset(asset,
        key: ValueKey(asset), excludeFromSemantics: true, fit: BoxFit.contain);
  }
}
