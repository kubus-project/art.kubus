import 'package:art_kubus/utils/page_progress.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('an empty page ends the list', () {
    final progress = const PageProgress().afterPage(
      succeeded: true,
      returnedCount: 0,
      newItemCount: 0,
      pageSize: 20,
    );

    expect(progress.hasMore, isFalse);
  });

  test('a page with no new rows ends the list', () {
    final progress = const PageProgress().afterPage(
      succeeded: true,
      returnedCount: 20,
      newItemCount: 0,
      pageSize: 20,
    );

    expect(progress.hasMore, isFalse);
  });

  test('two full pages dropped by ID may be skipped, the third ends paging',
      () {
    var progress = const PageProgress();
    for (var droppedPage = 1; droppedPage <= 2; droppedPage++) {
      progress = progress.afterPage(
        succeeded: true,
        returnedCount: 20,
        newItemCount: 0,
        droppedCount: 20,
        pageSize: 20,
      );
      expect(progress.hasMore, isTrue);
      expect(progress.consecutiveDroppedPages, droppedPage);
    }

    progress = progress.afterPage(
      succeeded: true,
      returnedCount: 20,
      newItemCount: 0,
      droppedCount: 20,
      pageSize: 20,
    );

    expect(progress.hasMore, isFalse);
    expect(progress.consecutiveDroppedPages, 3);
    expect(progress.consumedCount, 60);
  });

  test('a page with a new item resets the dropped-page streak', () {
    var progress = const PageProgress();
    for (var droppedPage = 0; droppedPage < 2; droppedPage++) {
      progress = progress.afterPage(
        succeeded: true,
        returnedCount: 20,
        newItemCount: 0,
        droppedCount: 20,
        pageSize: 20,
      );
    }

    progress = progress.afterPage(
      succeeded: true,
      returnedCount: 20,
      newItemCount: 1,
      droppedCount: 19,
      pageSize: 20,
    );
    expect(progress.hasMore, isTrue);
    expect(progress.consecutiveDroppedPages, 0);

    progress = progress.afterPage(
      succeeded: true,
      returnedCount: 20,
      newItemCount: 0,
      droppedCount: 20,
      pageSize: 20,
    );
    expect(progress.hasMore, isTrue);
    expect(progress.consecutiveDroppedPages, 1);
  });

  test('a partly dropped page with no new item still ends paging', () {
    final progress = const PageProgress().afterPage(
      succeeded: true,
      returnedCount: 20,
      newItemCount: 0,
      droppedCount: 19,
      pageSize: 20,
    );

    expect(progress.hasMore, isFalse);
    expect(progress.consecutiveDroppedPages, 0);
  });

  test('a reached total can end a list before an empty page', () {
    final progress = const PageProgress(consumedCount: 20).afterPage(
      succeeded: true,
      returnedCount: 4,
      newItemCount: 4,
      total: 24,
    );

    expect(progress.hasMore, isFalse);
  });

  test('only the current page session accepts a response', () {
    final session = PageSession();
    final first = session.start();
    final second = session.start();

    expect(session.isCurrent(first), isFalse);
    expect(session.isCurrent(second), isTrue);
  });

  test('a pending load-more is consumed once and reset with a new session', () {
    final session = PageSession();
    final first = session.start();

    session.markLoadMorePending();
    expect(session.takePendingLoadMore(), isTrue);
    expect(session.takePendingLoadMore(), isFalse);

    session.markLoadMorePending();
    final second = session.start();
    expect(session.isCurrent(first), isFalse);
    expect(session.isCurrent(second), isTrue);
    expect(session.takePendingLoadMore(), isFalse);
  });

  test('a verified short offset page ends the list', () {
    final progress = const PageProgress().afterPage(
      succeeded: true,
      returnedCount: 7,
      newItemCount: 7,
      pageSize: 20,
      shortPageEndsList: true,
    );

    expect(progress.hasMore, isFalse);
  });

  test('a short page continues when the server page cap is lower than asked',
      () {
    final progress = const PageProgress().afterPage(
      succeeded: true,
      returnedCount: 10,
      newItemCount: 10,
      pageSize: 20,
    );

    expect(progress.hasMore, isTrue);
  });

  test('a short cursor page continues while the server returns a cursor', () {
    final progress = const PageProgress().afterPage(
      succeeded: true,
      returnedCount: 4,
      newItemCount: 4,
      pageSize: 50,
      serverHasMore: true,
    );

    expect(progress.hasMore, isTrue);
  });

  test('an empty cursor page ends even when the server returns a cursor', () {
    final progress = const PageProgress().afterPage(
      succeeded: true,
      returnedCount: 0,
      newItemCount: 0,
      pageSize: 50,
      serverHasMore: true,
    );

    expect(progress.hasMore, isFalse);
  });

  test('a server no-more answer ends the list', () {
    final progress = const PageProgress().afterPage(
      succeeded: true,
      returnedCount: 20,
      newItemCount: 20,
      pageSize: 20,
      serverHasMore: false,
    );

    expect(progress.hasMore, isFalse);
  });

  test('a total larger than returned rows cannot keep an empty page alive', () {
    final first = const PageProgress().afterPage(
      succeeded: true,
      returnedCount: 20,
      newItemCount: 20,
      pageSize: 20,
      total: 40,
    );
    final empty = first.afterPage(
      succeeded: true,
      returnedCount: 0,
      newItemCount: 0,
      pageSize: 20,
      total: 40,
    );

    expect(first.hasMore, isTrue);
    expect(empty.hasMore, isFalse);
  });

  test('a missing total allows a full page to continue', () {
    final progress = const PageProgress().afterPage(
      succeeded: true,
      returnedCount: 20,
      newItemCount: 20,
      pageSize: 20,
    );

    expect(progress.hasMore, isTrue);
  });

  test('a reached total can end a full page early', () {
    final progress = const PageProgress(consumedCount: 20).afterPage(
      succeeded: true,
      returnedCount: 20,
      newItemCount: 20,
      pageSize: 20,
      total: 40,
    );

    expect(progress.hasMore, isFalse);
    expect(progress.consumedCount, 40);
  });

  test('a failed request preserves progress for retry', () {
    final progress = const PageProgress(consumedCount: 20).afterPage(
      succeeded: false,
      returnedCount: 0,
      newItemCount: 0,
      pageSize: 20,
    );

    expect(progress.hasMore, isTrue);
    expect(progress.consumedCount, 20);
  });

  test('a new session resets progress', () {
    const progress = PageProgress(hasMore: false, consumedCount: 80);
    const reset = PageProgress();

    expect(progress.hasMore, isFalse);
    expect(reset.hasMore, isTrue);
    expect(reset.consumedCount, 0);
  });
}
