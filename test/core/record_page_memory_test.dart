import 'package:art_kubus/core/public_entry_navigation.dart';
import 'package:art_kubus/core/record_page_memory.dart';
import 'package:art_kubus/services/account_identity.dart';
import 'package:art_kubus/services/share/share_types.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final navigation = PublicEntryNavigation.instance;
  late String originalAccount;

  setUp(() {
    originalAccount = AccountIdentity.accountKey;
    RecordPageMemory.resetForTest();
    navigation.clock = DateTime.utc(2026, 12, 29, 12).toLocal;
  });

  tearDown(() {
    AccountIdentity.setAccountKey(originalAccount);
    RecordPageMemory.resetForTest();
    navigation.clock = DateTime.now;
  });

  test('is shared only by the same kind and record', () {
    final first = RecordPageMemory.of(ShareEntityType.post, ' post-1 ');
    expect(RecordPageMemory.of(ShareEntityType.post, 'post-1'), same(first));
    expect(
      RecordPageMemory.of(ShareEntityType.artwork, 'post-1'),
      isNot(same(first)),
    );
    expect(
      RecordPageMemory.of(ShareEntityType.post, 'post-2'),
      isNot(same(first)),
    );
  });

  test('account round trips invalidate memories without an intermediate lookup',
      () {
    AccountIdentity.setAccountKey('');
    final guest = RecordPageMemory.of(ShareEntityType.post, 'post-1')
      ..write(
        text: 'guest words',
        replyToCommentId: 'guest-parent',
        replyToAuthorName: 'Guest',
      );
    guest.endSend(guest.beginSend()!,
        confirmed: false, unsaid: RecordPageUnsaidFailure.unconfirmed);
    guest.countsNow('view_count');

    AccountIdentity.setAccountKey('account-a');
    AccountIdentity.setAccountKey('');
    final freshGuest = RecordPageMemory.of(ShareEntityType.post, 'post-1');
    expect(freshGuest, isNot(same(guest)));
    expect(freshGuest.draft, isNull);
    expect(freshGuest.takeUnsaidFailure(), isNull);
    expect(freshGuest.countsNow('view_count'), isTrue);

    AccountIdentity.setAccountKey('account-a');
    final accountA = RecordPageMemory.of(ShareEntityType.post, 'post-1')
      ..write(
        text: 'account A words',
        replyToCommentId: 'account-parent',
        replyToAuthorName: 'A',
      );
    accountA.endSend(accountA.beginSend()!,
        confirmed: false, unsaid: RecordPageUnsaidFailure.failed);
    accountA.countsNow('view_count');

    AccountIdentity.setAccountKey('');
    AccountIdentity.setAccountKey('account-a');
    final freshAccountA = RecordPageMemory.of(ShareEntityType.post, 'post-1');
    expect(freshAccountA, isNot(same(accountA)));
    expect(freshAccountA.draft, isNull);
    expect(freshAccountA.takeUnsaidFailure(), isNull);
    expect(freshAccountA.countsNow('view_count'), isTrue);
  });
  test('account changes discard guest and prior account memories', () {
    AccountIdentity.setAccountKey('');
    final guest = RecordPageMemory.of(ShareEntityType.post, 'post-1')
      ..countsNow('view_count')
      ..write(
        text: 'guest words',
        replyToCommentId: null,
        replyToAuthorName: null,
      );
    AccountIdentity.setAccountKey('account-a');
    final firstAccount = RecordPageMemory.of(ShareEntityType.post, 'post-1')
      ..countsNow('view_count')
      ..write(
        text: 'account A words',
        replyToCommentId: 'reply-a',
        replyToAuthorName: 'A',
      );
    expect(RecordPageMemory.of(ShareEntityType.post, 'post-1').draft?.text,
        'account A words');
    final sending = firstAccount.beginSend()!;
    AccountIdentity.setAccountKey('account-b');
    firstAccount.endSend(sending,
        confirmed: false, unsaid: RecordPageUnsaidFailure.failed);
    final secondAccount = RecordPageMemory.of(ShareEntityType.post, 'post-1');
    expect(secondAccount, isNot(same(firstAccount)));
    expect(secondAccount.draft, isNull);
    expect(secondAccount.takeUnsaidFailure(), isNull);
    expect(secondAccount.countsNow('view_count'), isTrue);
    expect(guest.draft?.text, 'guest words');
    expect(firstAccount.draft?.text, 'account A words');
  });

  test('write preserves actions for words and erases an empty draft', () {
    final memory = RecordPageMemory.of(ShareEntityType.post, 'post-1');
    final action = Object();
    memory.write(
      text: 'words',
      replyToCommentId: 'reply-1',
      replyToAuthorName: 'Maja',
      keptAction: action,
    );
    memory.write(
      text: 'new words',
      replyToCommentId: 'reply-1',
      replyToAuthorName: 'Maja',
    );
    expect(memory.draft?.keptAction, same(action));
    expect(memory.erase(), same(action));
    expect(memory.draft, isNull);
    memory.write(
        text: '',
        replyToCommentId: 'reply-1',
        replyToAuthorName: 'Maja',
        keptAction: action);
    expect(memory.draft?.keptAction, same(action),
        reason: 'only restoring an action may seed a wordless draft');
  });

  test('keep binds a settled action without changing an active send', () {
    final memory = RecordPageMemory.of(ShareEntityType.post, 'post-1')
      ..write(
        text: 'continued words',
        replyToCommentId: 'parent',
        replyToAuthorName: 'Maja',
      );
    final revision = memory.draft!.revision;
    final sending = memory.beginSend()!;
    final action = Object();
    memory.keep(action);
    expect(memory.draft?.text, 'continued words');
    expect(memory.draft?.replyToCommentId, 'parent');
    expect(memory.draft?.replyToAuthorName, 'Maja');
    expect(memory.draft?.revision, revision);
    expect(memory.draft?.sending, isTrue);
    expect(memory.draft?.keptAction, same(action));
    memory.endSend(sending, confirmed: false, unsaid: null);

    memory.write(
      text: '',
      replyToCommentId: 'parent',
      replyToAuthorName: 'Maja',
      keptAction: action,
    );
    final emptyRevision = memory.draft!.revision;
    final nextAction = Object();
    memory.keep(nextAction);
    expect(memory.draft?.text, isEmpty);
    expect(memory.draft?.replyToCommentId, 'parent');
    expect(memory.draft?.revision, emptyRevision);
    expect(memory.draft?.keptAction, same(nextAction));
  });

  test('a confirmed send clears only its unchanged words', () {
    final memory = RecordPageMemory.of(ShareEntityType.post, 'post-1');
    expect(memory.beginSend(), isNull);
    memory.write(
      text: 'sent words',
      replyToCommentId: null,
      replyToAuthorName: null,
    );
    final number = memory.beginSend()!;
    expect(memory.draft?.sending, isTrue);
    expect(memory.beginSend(), isNull);
    memory.endSend(number + 1, confirmed: true, unsaid: null);
    expect(memory.draft?.sending, isTrue);
    memory.endSend(number, confirmed: true, unsaid: null);
    expect(memory.draft, isNull);

    memory.write(
      text: 'first words',
      replyToCommentId: null,
      replyToAuthorName: null,
    );
    final earlier = memory.beginSend()!;
    memory.clear();
    memory.write(
      text: 'same words typed again',
      replyToCommentId: 'new-parent',
      replyToAuthorName: 'Neza',
    );
    expect(memory.draft?.sending, isTrue);
    expect(memory.beginSend(), isNull);
    memory.endSend(earlier, confirmed: true, unsaid: null);
    expect(memory.draft?.text, 'same words typed again');
    expect(memory.draft?.replyToCommentId, 'new-parent');
    expect(memory.draft?.sending, isFalse);
    expect(memory.beginSend(), isNotNull);
  });

  test('an unsaid failure is remembered once and a said failure is not', () {
    final memory = RecordPageMemory.of(ShareEntityType.post, 'post-1');
    memory.write(
      text: 'retry words',
      replyToCommentId: 'parent',
      replyToAuthorName: 'Nina',
    );
    memory.endSend(memory.beginSend()!,
        confirmed: false, unsaid: RecordPageUnsaidFailure.failed);
    expect(memory.takeUnsaidFailure(), RecordPageUnsaidFailure.failed);
    expect(memory.takeUnsaidFailure(), isNull);
    expect(memory.draft?.text, 'retry words');
    expect(memory.draft?.replyToCommentId, 'parent');
    memory.endSend(memory.beginSend()!, confirmed: false, unsaid: null);
    expect(memory.takeUnsaidFailure(), isNull);
  });

  test('test reset drops the lookup without disposing a held memory', () {
    final held = RecordPageMemory.of(ShareEntityType.post, 'post-1')
      ..write(
        text: 'held words',
        replyToCommentId: null,
        replyToAuthorName: null,
      );
    RecordPageMemory.resetForTest();
    final fresh = RecordPageMemory.of(ShareEntityType.post, 'post-1');
    expect(fresh, isNot(same(held)));
    expect(fresh.draft, isNull);
    expect(held.draft?.text, 'held words');
  });

  test('each effect counts once per thirty minutes', () {
    var now = DateTime.utc(2026, 12, 29, 12);
    navigation.clock = () => now;
    final memory = RecordPageMemory.of(ShareEntityType.artwork, 'art-1');
    expect(memory.countsNow('view_count'), isTrue);
    expect(memory.countsNow('view_count'), isFalse);
    expect(memory.countsNow('artwork_viewed'), isTrue);
    now = now.add(const Duration(minutes: 29));
    expect(memory.countsNow('view_count'), isFalse);
    now = now.add(const Duration(minutes: 2));
    expect(memory.countsNow('view_count'), isTrue);
    expect(memory.countsNow('phone_effects'), isTrue);
  });
}
