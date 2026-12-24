import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';

import '../config/config.dart';
import '../services/backend_api_service.dart';

/// Failure categories for Support Center requests, mapped from the backend
/// contract's status codes so every entry point shows the same copy.
enum SupportFailure {
  signIn,
  accountIdentity,
  notFound,
  closed,

  /// The server refused what was sent and named no field of the form.
  invalid,

  /// Refused, and the server named the field.
  invalidSubject,
  invalidMessage,
  rateLimited,
  generic,
}

SupportFailure classifySupportFailure(Object error) {
  if (error is BackendApiRequestException) {
    switch (error.statusCode) {
      case 400:
        return _refusal(error.body);
      case 401:
        return SupportFailure.signIn;
      case 403:
        return SupportFailure.accountIdentity;
      case 404:
        return SupportFailure.notFound;
      case 409:
        return SupportFailure.closed;
      case 429:
        return SupportFailure.rateLimited;
    }
  }
  return SupportFailure.generic;
}

/// The server's sentence starts with the name of the field it refuses.
SupportFailure _refusal(String? body) {
  var said = '';
  try {
    final decoded = jsonDecode(body ?? '');
    if (decoded is Map) said = (decoded['error'] ?? '').toString();
  } catch (_) {
    // No readable answer names no field.
  }
  return switch (said.split(' ').first) {
    'subject' => SupportFailure.invalidSubject,
    'message' => SupportFailure.invalidMessage,
    _ => SupportFailure.invalid,
  };
}

/// A Support request or reply that the sign-in gate interrupted.
///
/// Held in memory only, so the visitor's text never reaches storage (the same
/// rule the pending-action intents follow). The sign-in redirect replaces the
/// Support screen, which is why the draft lives here rather than in the screen.
@immutable
class SupportDraft {
  const SupportDraft({
    required this.section,
    required this.fields,
    this.ticketId,
    this.includePlatform = false,
    this.replies = const <String, String>{},
  });

  /// [SupportSection] name the draft belongs to: contact, bug or requests.
  final String section;

  /// Raw field text by name: subject, message, steps, expected, actual, reply.
  final Map<String, String> fields;

  /// The request a reply belongs to; null for a new request.
  final String? ticketId;

  final bool includePlatform;

  /// Unsent replies by request id, as left on the Help page.
  final Map<String, String> replies;
}

/// Requester-side Support Center workflow: the signed-in account's request
/// history, one request's conversation, and the create and reply actions.
///
/// Screens own form and presentation state only. Every remote call goes
/// through [BackendApiService]; failures are kept as [SupportFailure] so each
/// entry point maps them to the same copy.
///
/// Replies and detail loads are only applied while they still belong to the
/// open request: a slower response for a request the visitor has left never
/// replaces the one on screen.
class SupportCenterProvider extends ChangeNotifier {
  SupportCenterProvider({bool? supportEnabled})
      : _supportEnabled =
            supportEnabled ?? AppConfig.isFeatureEnabled('supportTickets');

  final bool _supportEnabled;

  List<Map<String, dynamic>>? _tickets;
  bool _listLoading = false;
  SupportFailure? _listFailure;

  String? _openId;
  Map<String, dynamic>? _ticket;
  bool _ticketLoading = false;
  SupportFailure? _ticketFailure;

  /// Incremented by every detail load and by [closeTicket]. A response is
  /// applied only when its token is still the latest one.
  int _detailToken = 0;

  bool _replying = false;

  /// The request being read again after it took a reply.
  String? _reloadingReplyId;

  /// Why a reply did not go out, by request: said while that request is open,
  /// also when it failed after the visitor had left it.
  final Map<String, SupportFailure> _replyFailures = <String, SupportFailure>{};

  /// The request whose reply the server stored while its conversation has not
  /// been read back since.
  String? _unreadReplyId;

  /// Whether the Support Center is switched on for this build.
  bool get supportEnabled => _supportEnabled;

  // Everything below belongs to the account that was signed in when it was
  // loaded. This provider outlives a sign-out, so each getter answers only
  // while that same account is still signed in: after a logout or an account
  // switch the previous account's requests are gone at once, before any new
  // request returns, and responses still in flight for it are dropped.
  String? _scopeKey;
  bool _scoped = false;
  int _listToken = 0;

  /// Stable identity of the account behind [token]: the account id in the
  /// session token, so a refreshed token for the same account keeps its data.
  /// A token without a readable payload stands for itself.
  static String? accountKeyOf(String? token) {
    final value = (token ?? '').trim();
    if (value.isEmpty) return null;
    final parts = value.split('.');
    if (parts.length != 3) return value;
    try {
      final payload = jsonDecode(
        utf8.decode(base64Url.decode(base64Url.normalize(parts[1]))),
      );
      if (payload is Map) {
        for (final key in const <String>[
          'id',
          'userId',
          'sub',
          'walletAddress'
        ]) {
          final candidate = (payload[key] ?? '').toString().trim();
          if (candidate.isNotEmpty) return '$key:$candidate';
        }
      }
    } catch (_) {
      // Fall through: the token itself is the identity.
    }
    return value;
  }

  String? _currentKey() => accountKeyOf(BackendApiService().getAuthToken());

  bool get _inScope => _scoped && _currentKey() == _scopeKey;

  /// Binds the provider to the account asking now. When it is a different
  /// account (or a guest) from the one the data belongs to, the data is
  /// cleared and every pending response is invalidated.
  void _enterScope() {
    final key = _currentKey();
    if (_scoped && key == _scopeKey) return;
    _scoped = true;
    _scopeKey = key;
    _tickets = null;
    _listFailure = null;
    _listLoading = false;
    _listToken++;
    _detailToken++;
    _openId = null;
    _ticket = null;
    _ticketLoading = false;
    _ticketFailure = null;
    _replying = false;
    _reloadingReplyId = null;
    _replyFailures.clear();
    _unreadReplyId = null;
  }

  List<Map<String, dynamic>>? get tickets => _inScope ? _tickets : null;
  bool get listLoading => _inScope && _listLoading;
  SupportFailure? get listFailure => _inScope ? _listFailure : null;

  String? get openId => _inScope ? _openId : null;
  Map<String, dynamic>? get ticket => _inScope ? _ticket : null;
  bool get ticketLoading => _inScope && _ticketLoading;
  SupportFailure? get ticketFailure => _inScope ? _ticketFailure : null;

  bool get replying => _inScope && _replying;

  /// The open request took a reply and is being read again.
  bool get replyReloading =>
      _inScope && _openId != null && _reloadingReplyId == _openId;
  SupportFailure? get replyFailure => _inScope ? _replyFailures[_openId] : null;

  /// True when a failed reload is of a conversation that took the reply.
  bool get replySentUnread =>
      _inScope && _openId != null && _unreadReplyId == _openId;

  /// The interrupted draft, with the account that wrote it (null for a guest).
  ({SupportDraft draft, String? ownerUserId})? _stash;

  /// Holds [draft] until the sign-in continuation restores it. Overwrites any
  /// earlier stash: only the most recent interrupted action is continuable.
  void stashDraft(SupportDraft draft, {String? ownerUserId}) {
    _stash = (draft: draft, ownerUserId: ownerUserId);
  }

  /// Returns and clears the stashed draft when it belongs to [section] and
  /// [ticketId] and was written by [currentUserId] or by a guest. A draft that
  /// belongs to another account is dropped; one for another screen stays put.
  SupportDraft? takeDraft({
    required String section,
    String? ticketId,
    String? currentUserId,
  }) {
    final stash = _stash;
    if (stash == null) return null;
    final owner = stash.ownerUserId;
    if (owner != null && owner != (currentUserId ?? '').trim()) {
      _stash = null;
      return null;
    }
    final draft = stash.draft;
    if (draft.section != section || draft.ticketId != ticketId) return null;
    _stash = null;
    return draft;
  }

  /// Unsent text left on the Help page, by the account that wrote it ('' for a
  /// guest). Memory only, like the interrupted draft.
  final Map<String, SupportDraft> _kept = <String, SupportDraft>{};

  /// The Help pages now standing, oldest first, each by how it keeps its text.
  final List<VoidCallback> _pages = <VoidCallback>[];

  /// How each of them takes back a text kept after it had opened.
  final Map<VoidCallback, VoidCallback> _takeBack =
      <VoidCallback, VoidCallback>{};

  // What became of a request or report whose form was no longer on screen.
  // Both are by the account that sent it, so another one never reads them.

  /// Failed sends, by account and the form they came from.
  final Map<(String, String), SupportFailure> _formFailures =
      <(String, String), SupportFailure>{};

  /// Stored sends not yet said at the list, by account: true for a report.
  final Map<String, bool> _sentUnseen = <String, bool>{};

  SupportFailure? formFailure(String owner, String section) =>
      _formFailures[(owner, section)];

  /// The form's next send, or leaving the form that said it, ends it. No
  /// notification: a page does this while it is being disposed.
  void clearFormFailure(String owner, String section) =>
      _formFailures.remove((owner, section));

  bool? sentUnseen(String owner) => _sentUnseen[owner];

  void clearSent(String owner) => _sentUnseen.remove(owner);

  /// A send from the form [draft] names failed. Its text is given back, to the
  /// page now open if there is one, and the form says so.
  void sendFailed(String owner, SupportDraft draft, SupportFailure failure) {
    keepUnsent(owner, draft);
    _formFailures[(owner, draft.section)] = failure;
    _giveBack();
  }

  /// A reply failed after its page had gone. Its text is given back, to the
  /// page now open if there is one; [replyFailure] already says why.
  void replyUnsent(String owner, SupportDraft draft) {
    keepUnsent(owner, draft);
    _giveBack();
  }

  void _giveBack() {
    if (_pages.isNotEmpty) _takeBack[_pages.last]?.call();
    notifyListeners();
  }

  /// A send was stored after its form had gone: the list says so.
  void sentLater(String owner, {required bool bug}) {
    _sentUnseen[owner] = bug;
    notifyListeners();
    // A history already read does not have the new request.
    if (tickets != null) unawaited(loadTickets());
  }

  /// A page has opened. The one it covers or replaces hands its text over now.
  void openPage(VoidCallback keep, VoidCallback takeBack) {
    if (_pages.isNotEmpty) _pages.last();
    _pages.add(keep);
    _takeBack[keep] = takeBack;
  }

  /// A page is going. Only the newest one keeps its text: signing in again
  /// builds a new page before the old one is gone, and the old one would bring
  /// back what has since been changed, cleared or sent.
  void closePage(VoidCallback keep) {
    if (_pages.isNotEmpty && _pages.last == keep) keep();
    _pages.remove(keep);
    _takeBack.remove(keep);
  }

  /// Keeps [draft] for [owner] when the page is left. What is already kept
  /// came from a send that failed meanwhile and fills only what [draft] leaves
  /// empty.
  void keepDraft(String owner, SupportDraft draft) =>
      _keep(owner, under: _kept[owner], over: draft);

  /// Gives back the text of a send that failed after its page was gone. Text
  /// kept since then is newer and stays.
  void keepUnsent(String owner, SupportDraft draft) =>
      _keep(owner, under: draft, over: _kept[owner]);

  void _keep(String owner, {SupportDraft? under, SupportDraft? over}) {
    Map<String, String> written(Map<String, String>? values) =>
        <String, String>{
          for (final entry in (values ?? const <String, String>{}).entries)
            if (entry.value.trim().isNotEmpty) entry.key: entry.value,
        };
    final fields = <String, String>{
      ...written(under?.fields),
      ...written(over?.fields),
    };
    final replies = <String, String>{
      ...written(under?.replies),
      ...written(over?.replies),
    };
    if (fields.isEmpty && replies.isEmpty) {
      _kept.remove(owner);
      return;
    }
    _kept[owner] = SupportDraft(
      section: (over ?? under)!.section,
      fields: fields,
      replies: replies,
      includePlatform:
          (under?.includePlatform ?? false) || (over?.includePlatform ?? false),
    );
  }

  /// The draft [owner] left, else the one a guest left (the same rule as
  /// [takeDraft]). It is handed out once.
  SupportDraft? takeKept(String owner) =>
      _kept.remove(owner) ?? _kept.remove('');

  /// Drops any interrupted draft, e.g. when the visitor cancels the continuation.
  void clearDraft() {
    _stash = null;
  }

  /// Settles who is signed in before guest or account is decided. A reload on
  /// the web leaves no bearer in the tab, and this page can be opened by its
  /// address without the app's own start: the browser session is asked then.
  Future<void> settleSession() async {
    final api = BackendApiService();
    try {
      await api.ensureAuthLoaded();
      if (!api.hasAuthSession) await api.restoreBrowserSessionForStart();
    } catch (_) {
      // An unreadable session is a guest.
    }
  }

  /// The signed-in account's requests, newest update first. Does nothing
  /// while the feature is off, so a disabled build sends no ticket traffic.
  Future<void> loadTickets() async {
    if (!_supportEnabled) return;
    // A cold open can reach here before the stored session is read; the
    // session must be known before deciding guest or signed in.
    await settleSession();
    _enterScope();
    if (_listLoading) return;
    final token = ++_listToken;
    _listLoading = true;
    _listFailure = null;
    notifyListeners();
    try {
      if (!BackendApiService().hasAuthSession) {
        _tickets = null;
        _listFailure = SupportFailure.signIn;
        return;
      }
      final loaded = await BackendApiService().getMySupportTickets();
      // The account may have changed while the request was in flight.
      if (token != _listToken) return;
      _tickets = loaded;
    } catch (error) {
      if (token != _listToken) return;
      _listFailure = classifySupportFailure(error);
    } finally {
      if (token == _listToken) {
        _listLoading = false;
        notifyListeners();
      }
    }
  }

  /// Loads one request with its conversation. A response that arrives after
  /// the visitor has opened a different request, or left the detail, is
  /// dropped.
  Future<void> openTicket(String id) async {
    if (!_supportEnabled) return;
    // The session must be known before the request is bound to an account.
    await settleSession();
    _enterScope();
    final token = ++_detailToken;
    _openId = id;
    // Never show the previous request's conversation under a new id.
    if (_ticket?['id']?.toString() != id) _ticket = null;
    _ticketLoading = true;
    _ticketFailure = null;
    notifyListeners();
    try {
      final ticket = await BackendApiService().getMySupportTicket(id);
      if (token != _detailToken) return;
      _ticket = ticket;
      _unreadReplyId = null;
    } catch (error) {
      if (token != _detailToken) return;
      final failure = classifySupportFailure(error);
      // The detail endpoint answers 400 only for a malformed id: report it as
      // a missing request, not as a form problem.
      _ticketFailure = switch (failure) {
        SupportFailure.invalid ||
        SupportFailure.invalidSubject ||
        SupportFailure.invalidMessage =>
          SupportFailure.notFound,
        _ => failure,
      };
    } finally {
      if (token == _detailToken) {
        _ticketLoading = false;
        notifyListeners();
      }
    }
  }

  /// Leaves the open request. Any load or reply still in flight for it is
  /// ignored when it returns.
  ///
  /// [shown] says the conversation was on screen. A reply's failure is kept
  /// until it has been.
  void closeTicket({bool shown = true}) {
    _detailToken++;
    _unreadReplyId = null;
    if (shown) clearReplyFailure();
    _openId = null;
    _ticket = null;
    _ticketLoading = false;
    _ticketFailure = null;
    notifyListeners();
  }

  /// The open request's reply failure is over. No notification: a page does
  /// this while it is being disposed.
  void clearReplyFailure() => _replyFailures.remove(_openId);

  /// Creates a support or bug request. Returns null when the server stored
  /// it, otherwise the failure to show. Never retried: the contract has no
  /// idempotency key, so a resend could open a duplicate request.
  Future<SupportFailure?> createTicket({
    required String subject,
    required String message,
    required String kind,
  }) async {
    try {
      await BackendApiService().createSupportTicket(
        subject: subject,
        message: message,
        kind: kind,
      );
      return null;
    } catch (error) {
      return classifySupportFailure(error);
    }
  }

  /// Adds a reply to request [id]. Returns null when the server stored it.
  ///
  /// The reply is sent once and never retried. [onStored] runs as soon as the
  /// server has it. Then, and on a 409 that means the request closed
  /// meanwhile, the request is reloaded so the screen shows what the server
  /// holds.
  Future<SupportFailure?> replyToTicket(
    String id,
    String text, {
    VoidCallback? onStored,
  }) async {
    // A second send while one is in flight must not reach the server.
    _enterScope();
    if (_replying || _reloadingReplyId == id) return SupportFailure.generic;
    final scope = _scopeKey;
    _replying = true;
    _replyFailures.remove(id);
    notifyListeners();

    SupportFailure? failure;
    try {
      await BackendApiService().replyToSupportTicket(id, text);
    } catch (error) {
      failure = classifySupportFailure(error);
    }

    if (scope != _currentKey()) {
      // The account changed while the reply was in flight: it belongs to the
      // old account's request, which is gone from this screen.
      return failure;
    }
    _replying = false;
    if (failure != null) _replyFailures[id] = failure;
    final stillOpen = _openId == id;
    if (stillOpen && (failure == null || failure == SupportFailure.closed)) {
      // Reloads and notifies. The reply error stays until the next action.
      if (failure == null) {
        _unreadReplyId = id;
        onStored?.call();
      }
      _reloadingReplyId = id;
      try {
        await openTicket(id);
      } finally {
        if (_reloadingReplyId == id) {
          _reloadingReplyId = null;
          notifyListeners();
        }
      }
      return failure;
    }
    if (failure == null) onStored?.call();
    notifyListeners();
    return failure;
  }
}
