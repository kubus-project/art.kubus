import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../core/page_address.dart';
import '../l10n/app_localizations.dart';
import '../providers/profile_provider.dart';
import '../providers/support_center_provider.dart';
import '../services/backend_api_service.dart';
import '../services/contextual_auth_gate.dart';
import '../utils/kubus_family_tokens.dart';
import '../widgets/common/kubus_cube.dart';
import '../widgets/common/kubus_flat_link.dart';
import '../widgets/common/kubus_icon.dart';
import '../widgets/kubus_snackbar.dart';
import '../widgets/navigation/kubus_inner_steps.dart';
import '../widgets/navigation/kubus_island.dart';
import '../widgets/navigation/kubus_page.dart';
import '../widgets/navigation/kubus_place.dart';
import '../widgets/support/support_faq.dart';
import '../widgets/support/support_request_form.dart';
import '../widgets/support/support_requests.dart';

/// Sections of the shared Help & support destination. Mobile settings, desktop
/// settings and the profile all open [SupportCenterScreen]; [initialSection]
/// selects the part.
enum SupportSection { faq, contact, bug, requests }

/// Requester-facing support hub: FAQ, contact and bug forms, and the signed-in
/// account's request history with replies. The request workflow itself lives
/// in [SupportCenterProvider]; this screen owns only form and presentation
/// state.
class SupportCenterScreen extends StatefulWidget implements KubusIslandAware {
  const SupportCenterScreen({
    super.key,
    this.initialSection = SupportSection.faq,
    this.resumeInterrupted = false,
    this.resumeTicketId,
  });

  final SupportSection initialSection;

  /// True when this screen was opened by the sign-in continuation. Only then
  /// may it restore a draft the gate interrupted; an ordinary open never does.
  final bool resumeInterrupted;

  /// The request whose reply was interrupted by sign-in, reopened on return.
  final String? resumeTicketId;

  @override
  State<SupportCenterScreen> createState() => _SupportCenterScreenState();
}

class _SupportCenterScreenState extends State<SupportCenterScreen>
    with KubusPageAddress<SupportCenterScreen> {
  @override
  String get pageAddress => _section == SupportSection.faq
      ? '/support'
      : '/support?section=${_section.name}';

  @override
  bool showAddress(Uri uri) {
    if (!super.showAddress(uri)) return false;
    final section =
        SupportSection.values.asNameMap()[uri.queryParameters['section']] ??
            SupportSection.faq;
    if (section != _section) _go(section);
    return true;
  }

  final _formKey = GlobalKey<FormState>();
  final _subject = SupportInput('subject');
  final _message = SupportInput('message');
  final _steps = SupportInput('steps');
  final _expected = SupportInput('expected');
  final _actual = SupportInput('actual');
  final _reply = TextEditingController();

  /// Unsent replies by request, so a text never moves to another request.
  final _replies = <String, String>{};

  /// The request whose reply is in [_reply]. Held here, because the provider
  /// forgets the open request when the session ends.
  String? _replyFor;

  /// What is on its way to the server: not unsent, so it is never kept.
  SupportDraft? _sending;
  String? _sendingReply;
  final _scroll = ScrollController();
  final _summaryKey = GlobalKey();
  final _summaryFocus = FocusNode(debugLabel: 'support-error-summary');

  late SupportSection _section;
  bool _includePlatform = false;
  bool _detailsOpen = false;
  bool _submitting = false;
  bool _drop = false;
  double _helpOffset = 0;
  String? _formError;
  String? _replyFormError;
  List<SupportInput> _invalid = const <SupportInput>[];

  late SupportCenterProvider _support;

  /// The account that owns what is typed here; '' for a guest.
  String? _owner;

  List<SupportInput> get _inputs =>
      <SupportInput>[_subject, _message, _steps, _expected, _actual];

  @override
  void initState() {
    super.initState();
    _support = context.read<SupportCenterProvider>();
    _section = widget.initialSection;
    // The provider outlives the page: a request left open is still open.
    _replyFor = _support.openId;
    _support.openPage(_keepText, _takeBack);
    if (_section == SupportSection.requests) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _support.loadTickets();
      });
    }
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      if (widget.resumeInterrupted) unawaited(_resumeInterruptedDraft());
      _restoreKept();
    });
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _support = context.read<SupportCenterProvider>();
    final owner =
        context.watch<ProfileProvider?>()?.currentUser?.accountId ?? '';
    final previous = _owner;
    _owner = owner;
    if (previous == null || previous == owner || previous.isEmpty) return;
    // The text belongs to the account that wrote it: it is put aside for that
    // account and the fields are empty for whoever is here now.
    _support.keepDraft(previous, _wholeDraft());
    for (final input in _inputs) {
      input.text.clear();
    }
    _reply.clear();
    _replies.clear();
    _replyFor = null;
    _includePlatform = false;
    _detailsOpen = false;
    _formError = null;
    _invalid = const <SupportInput>[];
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _restoreKept();
    });
  }

  String get _ownerKey {
    final owner = _owner ?? '';
    if (owner.isNotEmpty) return owner;
    // A session without its profile keeps its text apart from the account's:
    // while accounts change it may be the one that is leaving.
    final session = SupportCenterProvider.currentKey();
    return session == null ? '' : 'session:$session';
  }

  SupportDraft _wholeDraft() {
    final open = _replyFor;
    if (open != null) _replies[open] = _reply.text;
    final sent = _sending?.fields ?? const <String, String>{};
    return SupportDraft(
      section: _section.name,
      fields: <String, String>{
        for (final input in _inputs)
          if (!sent.containsKey(input.id)) input.id: input.text.text,
      },
      replies: <String, String>{
        for (final entry in _replies.entries)
          if (entry.key != _sendingReply) entry.key: entry.value,
      },
      includePlatform:
          _includePlatform && !(_sending?.includePlatform ?? false),
    );
  }

  /// What was typed here before and not sent comes back to empty fields.
  void _restoreKept() {
    final kept = _support.takeKept(_ownerKey);
    if (kept == null) return;
    final open = _replyFor;
    if (open != null && _reply.text.isEmpty) {
      _reply.text = kept.replies[open] ?? '';
    }
    setState(() {
      for (final input in _inputs) {
        if (input.text.text.isEmpty) {
          input.text.text = kept.fields[input.id] ?? '';
        }
      }
      // A request only visited holds an empty text, which gives way.
      for (final entry in kept.replies.entries) {
        if ((_replies[entry.key] ?? '').isEmpty) {
          _replies[entry.key] = entry.value;
        }
      }
      _includePlatform = _includePlatform || kept.includePlatform;
    });
  }

  /// Restores a draft the sign-in gate interrupted, when this screen was opened
  /// by the continuation. Ordinary opens find nothing to restore.
  Future<void> _resumeInterruptedDraft() async {
    final support = _support;
    final draft = support.takeDraft(
      section: _section.name,
      ticketId: widget.resumeTicketId,
      currentUserId: _currentUserId(),
    );
    if (draft == null || !mounted) return;
    setState(() {
      for (final input in _inputs) {
        input.text.text = draft.fields[input.id] ?? '';
      }
      _reply.text = draft.fields['reply'] ?? '';
      _includePlatform = draft.includePlatform;
    });
    final ticketId = draft.ticketId;
    if (ticketId != null) {
      _replyFor = ticketId;
      support.loadTickets();
      await support.openTicket(ticketId);
    }
  }

  /// The signed-in account's id, or null for a guest. Read from the owner, as
  /// the pending action provider does, so the two agree on ownership.
  String? _currentUserId() {
    return context.read<ProfileProvider?>()?.currentUser?.accountId;
  }

  /// The raw contact or bug form text, kept so the restored form shows the
  /// same fields the visitor filled in (not the composed bug report).
  SupportDraft _contactDraft({required bool bug}) => SupportDraft(
        section: bug ? SupportSection.bug.name : SupportSection.contact.name,
        fields: <String, String>{
          for (final input in _inputs)
            if (bug || input == _subject || input == _message)
              input.id: input.text.text,
        },
        includePlatform: bug && _includePlatform,
      );

  void _takeBack() {
    if (mounted) _restoreKept();
  }

  /// Kept as the page goes. A failure it showed has been seen.
  void _keepText() {
    _support.keepDraft(_ownerKey, _wholeDraft());
    _leaveSection();
  }

  /// What the part on screen has said about earlier sends is not said again.
  void _leaveSection() {
    if (_section == SupportSection.contact || _section == SupportSection.bug) {
      _support.clearFormFailure(_ownerKey, _section.name);
    } else if (_section != SupportSection.requests) {
      return;
    } else if (_support.openId == null) {
      _support.clearSent(_ownerKey);
    } else if (_support.ticket != null) {
      _support.clearReplyFailure();
    }
  }

  @override
  void dispose() {
    _support.closePage(_keepText);
    for (final input in _inputs) {
      input.dispose();
    }
    _reply.dispose();
    _scroll.dispose();
    _summaryFocus.dispose();
    super.dispose();
  }

  void _go(SupportSection section) {
    if (_section == SupportSection.faq && _scroll.hasClients) {
      _helpOffset = _scroll.offset;
    }
    _leaveSection();
    _closeTicket();
    setState(() {
      _section = section;
      _formError = null;
      _invalid = const <SupportInput>[];
      _replyFormError = null;
    });
    pageAddressChanged();
    if (section == SupportSection.requests) _support.loadTickets();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !_scroll.hasClients) return;
      final to = section == SupportSection.faq ? _helpOffset : 0.0;
      _scroll.jumpTo(to.clamp(0, _scroll.position.maxScrollExtent).toDouble());
    });
  }

  void _openTicket(String id) {
    _support.clearSent(_ownerKey);
    _storeReply();
    _replyFor = id;
    _reply.text = _replies[id] ?? '';
    setState(() => _replyFormError = null);
    _support.openTicket(id);
  }

  void _storeReply() {
    final id = _replyFor;
    if (id != null) _replies[id] = _reply.text;
  }

  void _closeTicket() {
    _storeReply();
    _replyFor = null;
    _reply.clear();
    _replyFormError = null;
    _support.closeTicket(shown: _inConversation && _support.ticket != null);
  }

  /// Runs the existing protected-action flow for a visitor without a session.
  /// Returns true when the action may proceed now.
  ///
  /// A submit or reply passes [actionType] and [draft]. The draft is stashed
  /// before the gate can route away, because the sign-in redirect replaces this
  /// screen; the redirect reopens [SupportSection] with the same arguments and
  /// the continuation restores the draft there.
  Future<bool> _ensureSignedIn({
    PendingActionType? actionType,
    String? ticketId,
    SupportDraft? draft,
  }) async {
    // A Send can arrive before the stored session has loaded on a cold open;
    // the gate must not treat that visitor as a guest.
    await _support.settleSession();
    if (!mounted) return false;
    if (BackendApiService().hasAuthSession) return true;
    final l10n = AppLocalizations.of(context)!;
    if (draft != null) _support.stashDraft(draft);
    final proceed = await const ContextualAuthGate().ensureAuthenticated(
      context,
      actionLabel: l10n.supportSignInActionLabel,
      actionType: actionType,
      targetType:
          actionType == null ? null : PendingActionTargetType.supportRequest,
      targetId: actionType == null ? null : (ticketId ?? 'new'),
      returnRoute: '/support',
      returnArguments: <String, String>{
        'section': _section.name,
        if (ticketId != null) 'ticketId': ticketId,
      },
      sourceScreen: 'support_center',
    );
    if (!mounted) return false;
    return proceed;
  }

  /// The sign-in card's action. The gate reports false even when the visitor
  /// completed the sign-in journey, so the history is refreshed whenever a
  /// session exists afterwards, not only when the gate returned true.
  Future<void> _signInThenRefresh() async {
    final support = _support;
    final tokenBefore = BackendApiService().getAuthToken();
    if (BackendApiService().hasAuthSession && _sessionRefused(support)) {
      await _openSignIn(ticketId: support.openId);
      // Backing out of the sign-in route with the same refused session changes
      // nothing, so no request is repeated.
      if (BackendApiService().getAuthToken() == tokenBefore) return;
    } else {
      await _ensureSignedIn();
    }
    if (!mounted || !BackendApiService().hasAuthSession) return;
    final id = support.openId;
    if (id != null) {
      await support.openTicket(id);
    } else {
      await support.loadTickets();
    }
  }

  /// True when the server refused the stored session (HTTP 401) for the
  /// history or the open request. The app still holds the token, so the
  /// protected-action gate would report a signed-in visitor and do nothing.
  bool _sessionRefused(SupportCenterProvider support) =>
      support.listFailure == SupportFailure.signIn ||
      support.ticketFailure == SupportFailure.signIn;

  /// Opens the sign-in route for a refused session, returning to this section
  /// (and the request, for a reply). The same route the other screens use for a
  /// 401; an interrupted draft is stashed first so it is restored on return.
  Future<void> _openSignIn({SupportDraft? draft, String? ticketId}) async {
    if (draft != null) {
      // Only a refused session reaches here with a draft, so the draft was
      // written by the signed-in account: bind it to that account, so a
      // different account signing in next never receives it. A draft with no
      // readable account id is bound to the session identity instead, which
      // no other account matches.
      final owner = _currentUserId() ?? SupportCenterProvider.currentKey();
      if (!mounted) return;
      _support.stashDraft(draft, ownerUserId: owner);
    }
    await Navigator.of(context).pushNamed(
      '/sign-in',
      arguments: <String, Object?>{
        'redirectRoute': '/support',
        'redirectArguments': <String, String>{
          'section': _section.name,
          if (ticketId != null) 'ticketId': ticketId,
        },
      },
    );
  }

  /// Recovers from a 401 on a create or reply: a refused session goes to the
  /// sign-in route, a visitor without a session goes through the gate.
  Future<void> _recoverFromSignIn({
    PendingActionType? actionType,
    String? ticketId,
    required SupportDraft draft,
  }) async {
    if (!mounted) return;
    if (BackendApiService().hasAuthSession) {
      await _openSignIn(draft: draft, ticketId: ticketId);
    } else {
      await _ensureSignedIn(
        actionType: actionType,
        ticketId: ticketId,
        draft: draft,
      );
    }
  }

  /// The field the server named in refusing the form on screen.
  SupportInput? get _refused =>
      switch (_support.formFailure(_ownerKey, _section.name)) {
        SupportFailure.invalidSubject => _subject,
        SupportFailure.invalidMessage => _message,
        _ => null,
      };

  /// The refused field has been changed: nothing is marked any more.
  void _mend() => setState(() {
        _support.clearFormFailure(_ownerKey, _section.name);
        _formError = null;
        _invalid = const <SupportInput>[];
      });

  /// After a send that could not happen the first field to mend takes the
  /// focus and is brought into view; with none, the sentence above the button.
  void _showSummary() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final first = _invalid.isEmpty ? _refused : _invalid.first;
      final target = first == null
          ? _summaryKey.currentContext
          : first.field.currentContext;
      if (!mounted || target == null) return;
      (first?.focus ?? _summaryFocus).requestFocus();
      final reduce = MediaQuery.disableAnimationsOf(context);
      unawaited(Scrollable.ensureVisible(
        target,
        alignment: first == null ? 0 : 0.2,
        duration: reduce ? Duration.zero : const Duration(milliseconds: 180),
        curve: Curves.easeOut,
      ));
    });
  }

  String _composeBugReport() {
    final platform = kIsWeb ? 'web' : defaultTargetPlatform.name;
    return [
      for (final (heading, input) in [
        ('Issue', _message),
        ('Steps to reproduce', _steps),
        ('Expected behavior', _expected),
        ('Actual behavior', _actual),
      ])
        if (input.text.text.trim().isNotEmpty)
          '$heading:\n${input.text.text.trim()}',
      if (_includePlatform) 'Platform: $platform',
    ].join('\n\n');
  }

  Future<void> _submitRequest() async {
    if (_submitting) return;
    final l10n = AppLocalizations.of(context)!;
    final messenger = ScaffoldMessenger.of(context);
    final bug = _section == SupportSection.bug;

    setState(() {
      _formError = null;
      _invalid = const <SupportInput>[];
    });
    if (!(_formKey.currentState?.validate() ?? false)) {
      setState(() {
        _formError = l10n.supportErrorInvalid;
        _invalid = [
          for (final input in _inputs)
            if (input.field.currentState?.hasError ?? false) input,
        ];
      });
      _showSummary();
      return;
    }
    final message = bug ? _composeBugReport() : _message.text.text.trim();
    if (message.length > supportMaxMessageLength) {
      setState(() => _formError = l10n.supportFormReportTooLong);
      _showSummary();
      return;
    }
    final actionType =
        bug ? PendingActionType.supportBug : PendingActionType.supportContact;
    if (!await _ensureSignedIn(
          actionType: actionType,
          draft: _contactDraft(bug: bug),
        ) ||
        !mounted) {
      return;
    }

    final support = _support;
    final owner = _ownerKey;
    final sent = _contactDraft(bug: bug);
    _sending = sent;
    support.clearFormFailure(owner, sent.section);
    support.clearSent(owner);
    setState(() => _submitting = true);
    final failure = await support.createTicket(
      subject: _subject.text.text.trim(),
      message: message,
      kind: bug ? 'bug' : 'support',
    );
    _sending = null;
    final here = mounted && owner == _ownerKey;
    final onForm = here && _section.name == sent.section;
    if (mounted) setState(() => _submitting = false);

    if (failure == null) {
      if (here) {
        for (final input in _inputs) {
          input.text.clear();
        }
        _includePlatform = false;
        _detailsOpen = false;
        _drop = true;
        messenger.showKubusSnackBar(
          SnackBar(
            content: Text(
              bug ? l10n.supportBugSentToast : l10n.supportRequestSentToast,
            ),
          ),
        );
      }
      // Whoever has left the form is not moved; the list says it.
      if (onForm) {
        _go(SupportSection.requests);
      } else {
        support.sentLater(owner, bug: bug);
      }
      return;
    }
    // On its own form a refused session goes straight to signing in.
    if (onForm && failure == SupportFailure.signIn) {
      setState(() => _formError = supportFailureText(l10n, failure));
      _showSummary();
      await _recoverFromSignIn(
        actionType: actionType,
        draft: _contactDraft(bug: bug),
      );
      return;
    }
    // The text goes back to the account that wrote it, and its form says why.
    support.sendFailed(owner, sent, failure);
    if (onForm) _showSummary();
  }

  Future<void> _sendReply() async {
    final support = _support;
    final id = support.openId;
    if (support.replying ||
        support.replyReloading ||
        id == null ||
        support.ticket == null) {
      return;
    }
    final l10n = AppLocalizations.of(context)!;
    final text = _reply.text.trim();
    if (text.isEmpty) {
      setState(() => _replyFormError = l10n.supportFormRequiredError);
      return;
    }
    if (text.length > supportMaxMessageLength) {
      setState(() => _replyFormError = l10n.supportFormMessageTooLong);
      return;
    }
    if (!await _ensureSignedIn(
          actionType: PendingActionType.supportReply,
          ticketId: id,
          draft: SupportDraft(
            section: SupportSection.requests.name,
            ticketId: id,
            fields: <String, String>{'reply': _reply.text},
          ),
        ) ||
        !mounted) {
      return;
    }

    final owner = _ownerKey;
    final sent = _reply.text;
    _replies[id] = sent;
    _sendingReply = id;
    final unsent = SupportDraft(
      section: SupportSection.requests.name,
      fields: const <String, String>{},
      replies: <String, String>{id: sent},
    );
    setState(() => _replyFormError = null);
    final failure = await support.replyToTicket(id, text, onStored: () {
      // It is on the server: no longer unsent, and the field is free for the
      // next one. Another request may be open by now: its field is left alone.
      _sendingReply = null;
      _replies.remove(id);
      if (mounted && owner == _ownerKey && _replyFor == id) _reply.clear();
    });
    // What was written while a stored reply was read back stays.
    if (failure == null) return;
    _sendingReply = null;
    if (!mounted || owner != _ownerKey) {
      support.replyUnsent(owner, unsent);
      return;
    }
    if (failure == SupportFailure.signIn) {
      await _recoverFromSignIn(
        actionType: PendingActionType.supportReply,
        ticketId: id,
        draft: SupportDraft(
          section: SupportSection.requests.name,
          ticketId: id,
          fields: <String, String>{'reply': sent},
        ),
      );
    }
  }

  Widget _body(AppLocalizations l10n, SupportCenterProvider support) {
    final type = KubusFamilyType.of(context);
    // With the feature off only the questions answer; the request history
    // makes no ticket calls at all.
    if (_section != SupportSection.faq && !support.supportEnabled) {
      return Text(l10n.supportUnavailable, style: type.body);
    }
    switch (_section) {
      case SupportSection.faq:
        return SupportFaq(controller: _scroll);
      case SupportSection.contact:
      case SupportSection.bug:
        final bug = _section == SupportSection.bug;
        final failed = support.formFailure(_ownerKey, _section.name);
        return SupportRequestForm(
          // A form of its own for each part, so errors do not cross over.
          key: ValueKey<SupportSection>(_section),
          formKey: _formKey,
          bug: bug,
          subject: _subject,
          message: _message,
          steps: _steps,
          expected: _expected,
          actual: _actual,
          error: _formError ??
              (failed == null ? null : supportFailureText(l10n, failed)),
          invalid: _invalid.isNotEmpty
              ? _invalid
              : <SupportInput>[if (_refused case final refused?) refused],
          refused: _refused,
          onMend: _mend,
          summaryKey: _summaryKey,
          summaryFocus: _summaryFocus,
          submitting: _submitting,
          detailsOpen: _detailsOpen ||
              [_steps, _expected, _actual]
                  .any((input) => input.text.text.isNotEmpty),
          onAddDetails: () => setState(() => _detailsOpen = true),
          includePlatform: _includePlatform,
          onIncludePlatform: (value) =>
              setState(() => _includePlatform = value),
          onSubmit: _submitRequest,
        );
      case SupportSection.requests:
        if (support.openId == null) {
          final sentBug = support.sentUnseen(_ownerKey);
          return SupportRequestList(
            support: support,
            sent: sentBug == null
                ? null
                : sentBug
                    ? l10n.supportBugSentToast
                    : l10n.supportRequestSentToast,
            onOpen: _openTicket,
            onSignIn: _signInThenRefresh,
          );
        }
        return SupportConversation(
          support: support,
          reply: _reply,
          replyError: _replyFormError,
          onReply: _sendReply,
          onMendReply: () => setState(_support.clearReplyFailure),
          onSignIn: _signInThenRefresh,
          onNewRequest: () => _go(SupportSection.contact),
        );
    }
  }

  /// A request left open counts only on its own section: elsewhere it is not
  /// on screen, and Back must not spend itself closing it.
  bool get _inConversation =>
      _section == SupportSection.requests && _support.openId != null;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final support = context.watch<SupportCenterProvider>();
    final grid = KubusGrid.of(context);
    // On a phone the three other parts are a second level of the page.
    final level = grid.isPhone && _section != SupportSection.faq;
    final waiting = support.tickets
            ?.where((ticket) => ticket['status'] == 'pending')
            .length ??
        0;
    final parts = <SupportSection, (String, KubusGlyph)>{
      SupportSection.faq: (l10n.supportCenterSectionFaq, KubusGlyph.help),
      SupportSection.contact: (
        l10n.supportCenterSectionContact,
        KubusGlyph.mail
      ),
      SupportSection.bug: (l10n.supportCenterSectionBug, KubusGlyph.warning),
      SupportSection.requests: (
        waiting == 0
            ? l10n.supportCenterSectionRequests
            : '${l10n.supportCenterSectionRequests}\n($waiting)',
        KubusGlyph.list
      ),
    };
    // Under the cube the count has its own line; said and listed, it follows.
    String oneLine(String label) => label.replaceAll('\n', ' ');
    final stairWidth = grid.isDesktop
        ? grid.titleWidth - grid.gap
        : grid.width - 2 * grid.gutter;
    final steps = KubusStairSteps.fit(
      grid: grid,
      width: stairWidth,
      count: parts.length,
    );
    final column = steps.column;
    // On a wide window a label has the width of its step, and where the
    // longest word needs more it reaches a little further: the labels stay
    // under their cubes.
    final reach = grid.isDesktop
        ? math.min(
            steps.gap,
            math.max(
              math.max(KubusCube.labelOverhang, steps.gap / 2),
              (KubusCube.longestWordWidth(
                              context, parts.values.map((part) => part.$1)) -
                          column) /
                      2 +
                  1,
            ),
          )
        : KubusCube.labelOverhang;
    List<KubusCubeItem> cubes({required bool labelled}) => [
          for (final entry in parts.entries)
            KubusCubeItem.place(
              // On a phone the last cube stands on the margin, so its label
              // stays over it and takes two lines.
              labelReach: grid.isPhone && entry.key == SupportSection.requests
                  ? 0
                  : grid.isDesktop
                      ? reach
                      : null,
              id: 'support-${entry.key.name}',
              label: entry.value.$1,
              semanticLabel: oneLine(entry.value.$1),
              glyph: entry.value.$2,
              current: _section == entry.key,
              showLabel: labelled,
              drop: _drop && entry.key == SupportSection.requests,
              onDropped: () => setState(() => _drop = false),
              onPressed: () => _go(entry.key),
            ),
        ];
    // Only large text leaves no room under the cubes: the labels then leave
    // the stair (R58.8).
    final listed = !level &&
        (grid.width < 360 &&
                MediaQuery.textScalerOf(context).scale(15) > 19.5 ||
            !KubusCube.wordsFit(
              context,
              parts.values.map((part) => part.$1),
              column + 2 * (reach - KubusCube.labelOverhang),
            ) ||
            !KubusCube.labelsFit(context, cubes(labelled: true), column));
    final title = !level
        ? l10n.helpTitle
        : switch (_section) {
            SupportSection.contact => l10n.helpWriteTitle,
            SupportSection.bug => l10n.helpFixTitle,
            _ => l10n.helpRepliesTitle,
          };
    void stepBack() {
      if (_inConversation) {
        setState(_closeTicket);
      } else {
        _go(SupportSection.faq);
      }
    }

    return KubusInnerSteps(
      open: _inConversation || level,
      onBack: stepBack,
      child: KubusPage(
        title: title,
        place: KubusPlace.profile,
        controller: _scroll,
        holdSide: true,
        evenStair: true,
        onBack: () {
          if (_inConversation || level) {
            stepBack();
          } else if (Navigator.of(context).canPop()) {
            Navigator.of(context).pop();
          } else {
            Navigator.of(context).pushReplacementNamed('/home');
          }
        },
        stair: level ? const <KubusCubeItem>[] : cubes(labelled: !listed),
        side: [
          if (listed)
            for (final entry in parts.entries)
              Align(
                alignment: AlignmentDirectional.centerStart,
                child: KubusFlatLink(
                  key: ValueKey<String>('support-link-${entry.key.name}'),
                  label: oneLine(entry.value.$1),
                  onPressed: () => _go(entry.key),
                ),
              ),
          if (listed) const SizedBox(height: KubusSpace.s21),
        ],
        slivers: [
          SliverToBoxAdapter(
            child: Align(
              alignment: AlignmentDirectional.topStart,
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 900),
                child: _body(l10n, support),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
