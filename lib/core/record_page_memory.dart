import 'package:flutter/widgets.dart';

import '../services/account_identity.dart';
import '../services/share/share_types.dart';
import 'public_entry_navigation.dart';

enum RecordPageUnsaidFailure { failed, unconfirmed }

class RecordCommentDraft {
  const RecordCommentDraft({
    required this.text,
    required this.replyToCommentId,
    required this.replyToAuthorName,
    required this.keptAction,
    required this.revision,
    required this.sending,
  });

  final String text;
  final String? replyToCommentId;
  final String? replyToAuthorName;
  final Object? keptAction;
  final int revision;
  final bool sending;
}

/// What the app remembers about a record while it runs: the comment being
/// written there and when a view was last counted. It belongs to the account
/// and the record, not to a page, so a page that is replaced (a resize, a
/// turned tablet) or opened twice loses and doubles nothing.
class RecordPageMemory extends ChangeNotifier {
  RecordPageMemory._();

  static final Map<(ShareEntityType, String), RecordPageMemory> _memories =
      <(ShareEntityType, String), RecordPageMemory>{};
  static String? _lastAccountKey = _signedInAccountKey;

  static String? get _signedInAccountKey {
    final key = AccountIdentity.accountKey.trim();
    return key.isEmpty ? null : key;
  }

  static void _onIdentityChanged() =>
      AccountIdentity.whenLeavingOnPurpose(forget);

  static RecordPageMemory of(ShareEntityType type, String id) {
    // Asked for here and not by a page or provider: whoever writes the first
    // word also sees to it that it goes with its account. Told once each.
    AccountIdentity.addListener(_onIdentityChanged);
    AccountIdentity.addAnotherAccountListener(forget);
    final accountKey = _signedInAccountKey;
    if (accountKey != null && accountKey != _lastAccountKey) {
      _memories.clear();
      _lastAccountKey = accountKey;
    }
    final key = (type, id.trim());
    return _memories.putIfAbsent(key, () => RecordPageMemory._());
  }

  /// Clears record-local drafts and counters after an intentional account
  /// departure, notifying pages that still hold one of these memories.
  static void forget() {
    final memories = _memories.values.toList(growable: false);
    _memories.clear();
    _lastAccountKey = null;
    for (final memory in memories) {
      memory._draft = null;
      memory._sendingNumber = null;
      memory._nextNumber = 0;
      memory._unsaidFailure = null;
      memory._lastCounted.clear();
      memory.notifyListeners();
    }
    _memories.clear();
    _lastAccountKey = null;
  }

  @visibleForTesting
  static void resetForTest() {
    _memories.clear();
    _lastAccountKey = _signedInAccountKey;
  }

  RecordCommentDraft? _draft;
  int? _sendingNumber;
  int _nextNumber = 0;
  RecordPageUnsaidFailure? _unsaidFailure;
  final Map<String, DateTime> _lastCounted = <String, DateTime>{};

  RecordCommentDraft? get draft {
    final value = _draft;
    if (value == null) return null;
    return RecordCommentDraft(
      text: value.text,
      replyToCommentId: value.replyToCommentId,
      replyToAuthorName: value.replyToAuthorName,
      keptAction: value.keptAction,
      revision: value.revision,
      sending: _sendingNumber != null,
    );
  }

  void write({
    required String text,
    required String? replyToCommentId,
    required String? replyToAuthorName,
    Object? keptAction,
  }) {
    if (text.isEmpty && keptAction == null) {
      erase();
      return;
    }
    final action = keptAction ?? _draft?.keptAction;
    _draft = RecordCommentDraft(
      text: text,
      replyToCommentId: replyToCommentId,
      replyToAuthorName: replyToAuthorName,
      keptAction: action,
      revision: ++_nextNumber,
      sending: false,
    );
    notifyListeners();
  }

  Object? erase() {
    final draft = _draft;
    if (draft == null) return null;
    _draft = null;
    notifyListeners();
    return draft.keptAction;
  }

  void clear() => erase();

  void keep(Object action) {
    final value = _draft;
    if (value == null) return;
    _draft = RecordCommentDraft(
      text: value.text,
      replyToCommentId: value.replyToCommentId,
      replyToAuthorName: value.replyToAuthorName,
      keptAction: action,
      revision: value.revision,
      sending: value.sending,
    );
  }

  int? beginSend() {
    final value = _draft;
    if (value == null || _sendingNumber != null) return null;
    _sendingNumber = value.revision;
    notifyListeners();
    return value.revision;
  }

  void endSend(
    int number, {
    required bool confirmed,
    required RecordPageUnsaidFailure? unsaid,
  }) {
    if (_sendingNumber != number) return;
    _sendingNumber = null;
    final value = _draft;
    if (confirmed && value?.revision == number) _draft = null;
    if (!confirmed && unsaid != null) _unsaidFailure = unsaid;
    notifyListeners();
  }

  RecordPageUnsaidFailure? takeUnsaidFailure() {
    final result = _unsaidFailure;
    _unsaidFailure = null;
    return result;
  }

  void presentUnsaidFailure(
    bool Function() current,
    ValueChanged<RecordPageUnsaidFailure> show,
  ) {
    if (_unsaidFailure == null || !current()) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      // Taken only by a page that still shows this record, so it is not lost.
      if (!current()) return;
      final failure = takeUnsaidFailure();
      if (failure != null) show(failure);
    });
  }

  bool countsNow(String effect) {
    final current = PublicEntryNavigation.instance.now;
    final previous = _lastCounted[effect];
    if (previous != null &&
        current.difference(previous) < const Duration(minutes: 30)) {
      return false;
    }
    _lastCounted[effect] = current;
    return true;
  }
}
