import 'package:art_kubus/core/public_entry_navigation.dart';
import 'package:art_kubus/core/record_page_memory.dart';
import 'package:art_kubus/services/account_identity.dart';
import 'package:art_kubus/services/share/share_types.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/account_session_fixture.dart';

void main() {
  final navigation = PublicEntryNavigation.instance;
  late String originalAccount;

  setUp(() {
    originalAccount = AccountIdentity.accountKey;
    AccountSessionFixture.end();
    RecordPageMemory.resetForTest();
    navigation.clock = DateTime.utc(2026, 12, 29, 12).toLocal;
  });

  tearDown(() {
    AccountSessionFixture.end();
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

  test('a session gap keeps A words and replies but B starts fresh', () {
    AccountSessionFixture.start(accountId: 'account-a');
    final accountA = RecordPageMemory.of(ShareEntityType.post, 'post-1')
      ..write(
        text: 'A words through the gap',
        replyToCommentId: 'a-parent',
        replyToAuthorName: 'A reply author',
      );

    AccountSessionFixture.end();
    expect(
      RecordPageMemory.of(ShareEntityType.post, 'post-1'),
      same(accountA),
    );
    expect(accountA.draft?.text, 'A words through the gap');
    expect(accountA.draft?.replyToCommentId, 'a-parent');
    expect(accountA.draft?.replyToAuthorName, 'A reply author');

    AccountSessionFixture.start(accountId: 'account-b');
    final accountB = RecordPageMemory.of(ShareEntityType.post, 'post-1');
    expect(accountB, isNot(same(accountA)));
    expect(accountB.draft, isNull);
  });

  test('purposeful forget notifies open pages and clears guest memory', () {
    AccountSessionFixture.start(accountId: 'account-a');
    final memory = RecordPageMemory.of(ShareEntityType.post, 'post-1')
      ..write(
        text: 'A words before sign out',
        replyToCommentId: 'a-parent',
        replyToAuthorName: 'A reply author',
      );
    var notifications = 0;
    memory.addListener(() => notifications++);

    RecordPageMemory.forget();
    expect(notifications, 1);
    expect(memory.draft, isNull);

    AccountSessionFixture.end();
    final guest = RecordPageMemory.of(ShareEntityType.post, 'post-1');
    expect(guest, isNot(same(memory)));
    expect(guest.draft, isNull);
  });

  test('a sign out on purpose takes the words without any provider', () async {
    AccountSessionFixture.start(accountId: 'account-a');
    final memory = RecordPageMemory.of(ShareEntityType.post, 'post-1')
      ..write(
        text: 'A words before sign out',
        replyToCommentId: 'a-parent',
        replyToAuthorName: 'A reply author',
      );
    var notifications = 0;
    memory.addListener(() => notifications++);

    // As SettingsService signs out: the change is told first, its kind after.
    AccountIdentity.notifyListenersChanged();
    await AccountIdentity.runCleanup(
        AccountCleanupKind.signOut, () => Future<void>.delayed(Duration.zero));

    expect(memory.draft, isNull);
    expect(notifications, 1);
    AccountSessionFixture.end();
    final guest = RecordPageMemory.of(ShareEntityType.post, 'post-1');
    expect(guest.draft, isNull);
  });

  test('a session that only ended keeps the words for its person', () async {
    AccountSessionFixture.start(accountId: 'account-a');
    final memory = RecordPageMemory.of(ShareEntityType.post, 'post-1')
      ..write(
        text: 'A words through an ended session',
        replyToCommentId: null,
        replyToAuthorName: null,
      );

    AccountIdentity.notifyListenersChanged();
    await Future<void>.delayed(Duration.zero);

    expect(memory.draft?.text, 'A words through an ended session');
  });

  test('account changes discard guest and prior account memories', () {
    AccountSessionFixture.end();
    final guest = RecordPageMemory.of(ShareEntityType.post, 'post-1')
      ..countsNow('view_count')
      ..write(
        text: 'guest words',
        replyToCommentId: null,
        replyToAuthorName: null,
      );
    AccountSessionFixture.start(accountId: 'account-a');
    final firstAccount = RecordPageMemory.of(ShareEntityType.post, 'post-1')
      ..countsNow('view_count')
      ..write(
        text: 'account A words',
        replyToCommentId: 'reply-a',
        replyToAuthorName: 'A',
      );
    expect(firstAccount, isNot(same(guest)));
    expect(RecordPageMemory.of(ShareEntityType.post, 'post-1').draft?.text,
        'account A words');
    final sending = firstAccount.beginSend()!;
    AccountSessionFixture.start(accountId: 'account-b');
    firstAccount.endSend(sending,
        confirmed: false, unsaid: RecordPageUnsaidFailure.failed);
    final secondAccount = RecordPageMemory.of(ShareEntityType.post, 'post-1');
    expect(secondAccount, isNot(same(firstAccount)));
    expect(secondAccount.draft, isNull);
    expect(secondAccount.takeUnsaidFailure(), isNull);
    expect(secondAccount.countsNow('view_count'), isTrue);
    expect(guest.draft?.text, 'guest words');
    expect(firstAccount.draft, isNull,
        reason: 'a page that still holds it must not show it to account B');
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
