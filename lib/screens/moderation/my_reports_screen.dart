import 'dart:async';

import 'package:art_kubus/l10n/app_localizations.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart' show DateFormat;

import '../../services/account_identity.dart';
import '../../services/content_report_service.dart';
import '../../utils/kubus_date_format.dart';
import '../../utils/kubus_family_tokens.dart';
import '../../widgets/common/kubus_flat_link.dart';
import '../../widgets/forms/kubus_form.dart';
import '../../widgets/glass_components.dart';
import '../../widgets/kubus_snackbar.dart';
import '../../widgets/navigation/kubus_island.dart';
import '../../widgets/navigation/kubus_page.dart';
import '../../widgets/navigation/kubus_place.dart';
import '../../widgets/states/kubus_product_states.dart';
import '../../widgets/support/support_parts.dart';
import '../../widgets/common/kubus_account_watch.dart';
import '../../widgets/common/kubus_kind_square.dart';

String _statusLabel(AppLocalizations l10n, String status) {
  switch (status) {
    case 'triaged':
      return l10n.moderationStatusTriaged;
    case 'resolved':
      return l10n.moderationStatusResolved;
    case 'closed':
      return l10n.moderationStatusClosed;
    default:
      return l10n.moderationStatusOpen;
  }
}

String _outcomeLabel(AppLocalizations l10n, String outcome) {
  switch (outcome) {
    case 'no_action':
      return l10n.moderationOutcomeNoAction;
    case 'content_removed':
      return l10n.moderationOutcomeContentRemoved;
    case 'content_restricted':
      return l10n.moderationOutcomeContentRestricted;
    case 'account_action':
      return l10n.moderationOutcomeAccountAction;
    case 'referred':
      return l10n.moderationOutcomeReferred;
    default:
      return l10n.moderationOutcomeOther;
  }
}

/// Notes that could not be sent, by action and report or decision, with what
/// stopped them. Memory only; they outlive the page and go with the account.
abstract final class _UnsentNotes {
  static final Map<String, ({String note, ModerationActionOutcome outcome})>
      _notes = <String, ({String note, ModerationActionOutcome outcome})>{};

  /// Counts the accounts seen, so a late answer knows whose it is.
  static int account = 0;
  static bool _listening = false;

  static void listen() {
    if (_listening) return;
    _listening = true;
    AccountIdentity.addListener(forget);
  }

  static void forget() {
    account++;
    _notes.clear();
  }

  static ({String note, ModerationActionOutcome outcome})? of(String key) =>
      _notes[key];

  static void keep(String key, String note, ModerationActionOutcome outcome) =>
      _notes[key] = (note: note, outcome: outcome);

  static void remove(String key) => _notes.remove(key);
}

/// The signed-in person's own side of moderation: the reports they filed (with
/// the decision and its reasons, and one request for a second look) and the
/// decisions that affect their own content (with the statement of reasons and
/// one appeal). Nothing here names who reported what.
class MyReportsScreen extends StatefulWidget implements KubusIslandAware {
  const MyReportsScreen({super.key, this.service});

  static const String route = '/reports';

  final ContentReportService? service;

  @visibleForTesting
  static void forgetUnsentNotes() => _UnsentNotes.forget();

  @override
  State<MyReportsScreen> createState() => _MyReportsScreenState();
}

class _MyReportsScreenState extends State<MyReportsScreen> {
  late final ContentReportService _service =
      widget.service ?? ContentReportService();
  bool _loading = true;
  ModerationActionOutcome? _error;
  ModerationOverview _overview = const ModerationOverview();

  /// Only the latest load is applied.
  int _generation = 0;

  @override
  void initState() {
    super.initState();
    // Before the page's own listener, so the notes go first.
    _UnsentNotes.listen();
    AccountIdentity.addListener(_onAccountChanged);
    _load();
  }

  @override
  void dispose() {
    AccountIdentity.removeListener(_onAccountChanged);
    super.dispose();
  }

  /// Another account's page starts empty. The new one is read after the
  /// identity change has finished.
  void _onAccountChanged() {
    if (!mounted) return;
    _generation++;
    setState(() {
      _overview = const ModerationOverview();
      _loading = true;
      _error = null;
    });
    scheduleMicrotask(() {
      if (mounted) _load();
    });
  }

  /// [quiet] keeps the page on screen, so a sentence replaces its action at
  /// the same place.
  Future<void> _load({bool quiet = false}) async {
    final generation = ++_generation;
    if (!quiet) {
      setState(() {
        _loading = true;
        _error = null;
      });
    }
    final result = await _service.load();
    if (!mounted || generation != _generation) return;
    setState(() {
      _loading = false;
      final overview = result.overview;
      if (overview != null) {
        _overview = overview;
        _error = null;
      } else {
        _error = result.outcome;
      }
    });
  }

  /// Asks for the explanation, then sends it. The appeal needs one; a second
  /// look does not.
  Future<void> _askAndSend({
    required String keep,
    required String title,
    required bool noteRequired,
    required Future<ModerationActionOutcome> Function(String note) send,
  }) async {
    final account = _UnsentNotes.account;
    final kept = _UnsentNotes.of(keep);
    final l10n = AppLocalizations.of(context)!;
    final note = await showAccountModalBottomSheet<String>(
      context: context,
      isScrollControlled: true,
      // A drag would drop a typed note without asking.
      enableDrag: false,
      useSafeArea: true,
      backgroundColor: Colors.transparent,
      constraints: const BoxConstraints(maxWidth: 532),
      builder: (_) => _NoteSheet(
        title: title,
        required: noteRequired,
        initial: kept?.note ?? '',
        problem: kept == null ? null : _problemText(l10n, kept.outcome),
        onDiscard: () => _UnsentNotes.remove(keep),
      ),
    );
    if (note == null || !mounted) return;
    final outcome = await send(note);
    // Kept also when the page is gone, but never for another account.
    if (account == _UnsentNotes.account) {
      switch (outcome) {
        case ModerationActionOutcome.done:
        case ModerationActionOutcome.alreadyDone:
        case ModerationActionOutcome.notAvailable:
          _UnsentNotes.remove(keep);
        default:
          _UnsentNotes.keep(keep, note, outcome);
      }
    }
    if (!mounted) return;
    final text = _problemText(l10n, outcome);
    ScaffoldMessenger.of(context).showKubusSnackBar(
      SnackBar(content: Text(text), duration: const Duration(seconds: 3)),
    );
    if (outcome == ModerationActionOutcome.done ||
        outcome == ModerationActionOutcome.alreadyDone) {
      await _load(quiet: true);
    }
  }

  String _problemText(AppLocalizations l10n, ModerationActionOutcome outcome) =>
      switch (outcome) {
        ModerationActionOutcome.done => l10n.moderationActionSent,
        ModerationActionOutcome.alreadyDone => l10n.moderationActionAlreadySent,
        ModerationActionOutcome.notAvailable =>
          l10n.moderationActionUnavailable,
        ModerationActionOutcome.signInRequired => l10n.moderationSignInRequired,
        ModerationActionOutcome.tooManyRequests =>
          l10n.settingsExportTooManyRequests,
        ModerationActionOutcome.failed => l10n.commonActionFailedToast,
      };

  Widget _reasons(AppLocalizations l10n, String? text) {
    if ((text ?? '').trim().isEmpty) return const SizedBox.shrink();
    final type = KubusFamilyType.of(context);
    return Padding(
      padding: const EdgeInsets.only(top: KubusSpace.s8),
      child: Text.rich(
        TextSpan(children: [
          TextSpan(
              text: '${l10n.moderationReasonsLabel}: ',
              style: const TextStyle(fontWeight: FontWeight.w800)),
          TextSpan(text: text!.trim()),
        ]),
        style: type.body,
      ),
    );
  }

  Widget _sentence(String text) => Padding(
        padding: const EdgeInsets.only(top: KubusSpace.s8),
        child: Text(text, style: KubusFamilyType.of(context).body),
      );

  Widget _action(Key key, String label, VoidCallback onPressed) => Align(
        alignment: AlignmentDirectional.centerStart,
        child: KubusFlatLink(key: key, label: label, onPressed: onPressed),
      );

  Widget _reportEntry(AppLocalizations l10n, ReporterReport report) {
    final outcome = report.outcome;
    final decided = report.decidedAt;
    return _Entry(
      key: ValueKey<String>('my-report-${report.id}'),
      date: decided ?? report.createdAt,
      above: decided == null ? l10n.reportsSent : null,
      children: [
        Text(
          outcome == null
              ? _statusLabel(l10n, report.status)
              : '${_statusLabel(l10n, report.status)} · ${_outcomeLabel(l10n, outcome)}',
          style: KubusFamilyType.of(context).rowTitle,
        ),
        _reasons(l10n, report.outcomeReason),
        if (report.reconsiderationRequested)
          _sentence(l10n.moderationReconsiderationRequested)
        else if (report.canRequestReconsideration)
          _action(
            ValueKey<String>('reconsider-${report.id}'),
            l10n.moderationRequestReconsideration,
            () => _askAndSend(
              keep: 'reconsider:${report.id}',
              title: l10n.moderationRequestReconsideration,
              noteRequired: false,
              send: (note) =>
                  _service.requestReconsideration(report.id, note: note),
            ),
          ),
      ],
    );
  }

  /// What is true of the content now: a square and a sentence. Ink: shown
  /// again. Outlined: hidden. Blue: being looked at again.
  Widget _contentState(AppLocalizations l10n, DecisionAboutMe decision) {
    final colors = KubusFamilyColors.of(context);
    final (
      String? text,
      Color fill,
      Color edge
    ) = decision.contentState == 'restored'
        ? (l10n.moderationContentRestored, colors.ink, colors.ink)
        : decision.reinstatement == 'under_review'
            ? (
                l10n.moderationRestorationUnderReview,
                colors.active,
                colors.active
              )
            : decision.contentState == 'restricted'
                ? (l10n.moderationContentRestricted, colors.ground, colors.ink)
                : (null, colors.ground, colors.ground);
    if (text == null) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(top: KubusSpace.s13),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            margin: EdgeInsets.only(
                top: KubusKindSquare.topBeside(
                    context, KubusFamilyType.of(context).body)),
            width: 13,
            height: 13,
            decoration: BoxDecoration(
              color: fill,
              border: Border.fromBorderSide(BorderSide(color: edge, width: 2)),
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Text(text,
                key: ValueKey<String>('content-state-${decision.id}'),
                style: KubusFamilyType.of(context).body),
          ),
        ],
      ),
    );
  }

  Widget _decisionEntry(AppLocalizations l10n, DecisionAboutMe decision) {
    final result = decision.appealResult;
    return _Entry(
      key: ValueKey<String>('decision-${decision.id}'),
      date: decision.decidedAt,
      children: [
        Text(_outcomeLabel(l10n, decision.outcome),
            style: KubusFamilyType.of(context).rowTitle),
        _reasons(l10n, decision.statementOfReasons),
        _contentState(l10n, decision),
        if (result != null) ...[
          _sentence(result == 'reversed'
              ? l10n.moderationAppealReversed
              : l10n.moderationAppealUpheld),
          _reasons(l10n, decision.appealResultReason),
        ] else if (decision.appealRequested)
          _sentence(l10n.moderationAppealSent)
        else
          _action(
            ValueKey<String>('appeal-${decision.id}'),
            l10n.moderationAppeal,
            () => _askAndSend(
              keep: 'appeal:${decision.id}',
              title: l10n.moderationAppeal,
              noteRequired: true,
              send: (note) => _service.appeal(decision.id, note: note),
            ),
          ),
      ],
    );
  }

  Widget _heading(String text) => Padding(
        padding: const EdgeInsets.only(bottom: KubusSpace.s21),
        child: Semantics(
          header: true,
          child: Text(text,
              style: KubusFamilyType.of(context)
                  .heading
                  .copyWith(fontSize: 24, height: 29 / 24)),
        ),
      );

  List<Widget> _body(AppLocalizations l10n) {
    final type = KubusFamilyType.of(context);
    if (_loading) return const [KubusPageLoading()];
    final error = _error;
    final children = <Widget>[];
    if (error != null) {
      children.add(Text(
        error == ModerationActionOutcome.signInRequired
            ? l10n.moderationSignInRequired
            : l10n.moderationLoadFailed,
        style: type.body,
      ));
      if (error == ModerationActionOutcome.signInRequired) {
        children.add(Align(
          alignment: AlignmentDirectional.centerStart,
          child: KubusFlatLink(
            label: l10n.commonSignIn,
            onPressed: () => Navigator.of(context).pushNamed(
              '/sign-in',
              arguments: <String, Object?>{
                'redirectRoute': MyReportsScreen.route,
              },
            ),
          ),
        ));
      } else {
        children.add(
          Align(
            alignment: AlignmentDirectional.centerStart,
            child: KubusFlatLink(label: l10n.commonRetry, onPressed: _load),
          ),
        );
      }
    }
    final decisions = _overview.decisions;
    final reports = _overview.reports;
    if (error != null && decisions.isEmpty && reports.isEmpty) return children;
    if (decisions.isEmpty && reports.isEmpty) {
      children.add(Text(l10n.reportsNothing, style: type.body));
      return children;
    }
    children.addAll([
      _heading(l10n.moderationDecisionsHeading),
      if (decisions.isEmpty)
        Padding(
          padding: const EdgeInsets.only(bottom: KubusSpace.s55),
          child: Text(l10n.moderationNoDecisions, style: type.small),
        )
      else
        for (final decision in decisions) _decisionEntry(l10n, decision),
      _heading(l10n.moderationReportsHeading),
      if (reports.isEmpty)
        Text(l10n.moderationNoReports, style: type.small)
      else
        for (final report in reports) _reportEntry(l10n, report),
    ]);
    return children;
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final room = _Entry.hangingRoom(KubusGrid.of(context));
    return KubusPage(
      title: l10n.reportsTitle,
      place: KubusPlace.profile,
      // The word keeps clear of the column the days hang in.
      titleMaxWidth: room,
      slivers: [
        SliverToBoxAdapter(
          child: Align(
            alignment: AlignmentDirectional.topStart,
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 900),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: _body(l10n),
              ),
            ),
          ),
        ),
      ],
    );
  }
}

/// One dated entry. The day stands in a column of 89 px beside the words; from
/// 1024 px it hangs left of the reading line; with large text it stands above.
class _Entry extends StatelessWidget {
  const _Entry({super.key, this.date, this.above, required this.children});

  static const double _column = KubusSpace.s89;

  /// The title's width where the days can hang left of the reading line, or
  /// null where the title column is too narrow for both.
  static double? hangingRoom(KubusGrid grid) {
    if (!grid.isDesktop) return null;
    final room = grid.readingX - _column - 2 * KubusSpace.s13 - grid.titleX;
    return room >= 200 ? room : null;
  }

  final DateTime? date;

  /// Stands above the date when it is not the date of a decision.
  final String? above;
  final List<Widget> children;

  Widget? _numeral(BuildContext context) {
    final value = date?.toLocal();
    if (value == null) return null;
    final type = KubusFamilyType.of(context);
    final locale = AppLocalizations.of(context)!.localeName;
    final small = type.small.copyWith(height: 1.1);
    return Semantics(
      label: [
        if (above != null) above!,
        MaterialLocalizations.of(context).formatFullDate(value),
      ].join(', '),
      excludeSemantics: true,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          if (above != null) Text(above!, style: type.small),
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: AlignmentDirectional.centerStart,
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Text(KubusDateFormat.dayNumber(value, locale),
                    style: type.numeralLarge
                        .copyWith(fontWeight: FontWeight.w300, height: 1)),
                const SizedBox(width: 6),
                Padding(
                  padding: const EdgeInsets.only(bottom: 4),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(DateFormat.MMM(locale).format(value), style: small),
                      Text('${value.year}', style: small),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final numeral = _numeral(context);
    final words = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: children,
    );
    final Widget entry;
    if (MediaQuery.textScalerOf(context).scale(17) > 22) {
      entry = Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (numeral != null) ...[
            numeral,
            const SizedBox(height: KubusSpace.s8),
          ],
          words,
        ],
      );
    } else if (hangingRoom(KubusGrid.of(context)) != null) {
      entry = Stack(
        clipBehavior: Clip.none,
        children: [
          SizedBox(width: double.infinity, child: words),
          if (numeral != null)
            // Not Positioned: a day taller than its words keeps the next entry
            // at its distance.
            Transform.translate(
              offset: const Offset(-(_column + KubusSpace.s13), 0),
              child: SizedBox(width: _column, child: numeral),
            ),
        ],
      );
    } else {
      entry = Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(width: _column, child: numeral),
          const SizedBox(width: KubusSpace.s13),
          Expanded(child: words),
        ],
      );
    }
    return Padding(
      padding: const EdgeInsets.only(bottom: KubusSpace.s55),
      child: entry,
    );
  }
}

class _NoteSheet extends StatefulWidget {
  const _NoteSheet({
    required this.title,
    required this.required,
    required this.initial,
    required this.problem,
    required this.onDiscard,
  });

  final String title;
  final bool required;
  final String initial;

  /// Why this note did not go out last time.
  final String? problem;

  /// The person chose to lose what is typed.
  final VoidCallback onDiscard;

  @override
  State<_NoteSheet> createState() => _NoteSheetState();
}

class _NoteSheetState extends State<_NoteSheet> {
  static const int _limit = 2000;
  late final TextEditingController _note =
      TextEditingController(text: widget.initial);

  @override
  void initState() {
    super.initState();
    AccountIdentity.addListener(_close);
  }

  @override
  void dispose() {
    AccountIdentity.removeListener(_close);
    _note.dispose();
    super.dispose();
  }

  /// The "leave without sending" question, while it is up.
  Route<dynamic>? _question;

  /// The note, and the question about it, belong to the account that opened
  /// the sheet.
  void _close() {
    for (final route in [_question, ModalRoute.of(context)]) {
      if (route != null && route.isActive) route.navigator?.removeRoute(route);
    }
  }

  Future<void> _askToLeave() async {
    final l10n = AppLocalizations.of(context)!;
    final leave = await showKubusDialog<bool>(
      context: context,
      builder: (dialog) {
        _question = ModalRoute.of(dialog);
        return KubusAlertDialog(
          title: Text(l10n.reportsDiscardTitle),
          content: Text(l10n.reportsDiscardBody),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialog),
              child: Text(l10n.commonCancel),
            ),
            FilledButton(
              style: supportInkStyle(dialog),
              onPressed: () => Navigator.pop(dialog, true),
              child: Text(l10n.reportsDiscardLeave),
            ),
          ],
        );
      },
    );
    if (leave == true && mounted) {
      widget.onDiscard();
      Navigator.of(context).pop();
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final type = KubusFamilyType.of(context);
    final colors = KubusFamilyColors.of(context);
    final empty = _note.text.trim().isEmpty;
    return PopScope(
      canPop: empty,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _askToLeave();
      },
      // Opaque under the shared sheet, so the page does not show through.
      child: ColoredBox(
        color: colors.ground,
        child: BackdropGlassSheet(
          backgroundColor: colors.ground,
          borderRadius: BorderRadius.zero,
          enableBlur: false,
          showBorder: false,
          // Dragging is off, so no grip that promises it.
          showHandle: false,
          fallbackMinOpacity: 1,
          padding: const EdgeInsets.all(KubusSpace.s21),
          child: Flexible(
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Semantics(
                    header: true,
                    child: Text(widget.title, style: type.subheading),
                  ),
                  const SizedBox(height: KubusSpace.s21),
                  ExcludeSemantics(
                    child:
                        Text(l10n.moderationNoteHint, style: type.smallStrong),
                  ),
                  const SizedBox(height: KubusSpace.s8),
                  Semantics(
                    label: l10n.moderationNoteHint,
                    child: TextField(
                      key: const ValueKey<String>('moderation-note'),
                      controller: _note,
                      minLines: 3,
                      maxLines: 6,
                      maxLength: _limit,
                      style: kubusFlatFieldTextStyle(context),
                      onChanged: (_) => setState(() {}),
                      buildCounter: (context,
                              {required currentLength,
                              required maxLength,
                              required isFocused}) =>
                          _limit - currentLength > 200
                              ? null
                              : Text(
                                  l10n.reportsCharactersLeft(
                                      _limit - currentLength),
                                  style: type.small),
                      decoration: kubusFlatFieldDecoration(context),
                    ),
                  ),
                  if (widget.required)
                    Padding(
                      padding: const EdgeInsets.only(top: KubusSpace.s8),
                      child:
                          Text(l10n.moderationNoteRequired, style: type.small),
                    ),
                  const SizedBox(height: KubusSpace.s21),
                  if (widget.problem != null) SupportError(widget.problem!),
                  Theme(
                    data: KubusAlertDialog.actionTheme(context),
                    child: Wrap(
                      // Under an error the actions stand where it starts.
                      alignment: widget.problem == null
                          ? WrapAlignment.end
                          : WrapAlignment.start,
                      spacing: KubusSpace.s13,
                      runSpacing: KubusSpace.s8,
                      children: [
                        TextButton(
                          onPressed: () => Navigator.pop(context),
                          child: Text(l10n.commonCancel),
                        ),
                        FilledButton(
                          key: const ValueKey<String>('moderation-note-send'),
                          style: supportInkStyle(context),
                          onPressed: widget.required && empty
                              ? null
                              : () => Navigator.pop(context, _note.text.trim()),
                          child: Text(l10n.commonSend),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
