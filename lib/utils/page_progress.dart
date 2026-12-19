/// How many full pages in a row may consist only of rows dropped for their
/// ids before a pager treats the list as ended.
const int maxConsecutiveDroppedPages = 2;

/// Progress for one server-paged list during its current filter session.
///
/// A server total can end paging sooner, but cannot keep an otherwise exhausted
/// list alive. Request failures leave this value untouched so callers can retry.
class PageProgress {
  const PageProgress({
    this.hasMore = true,
    this.consumedCount = 0,
    this.consecutiveDroppedPages = 0,
  });

  final bool hasMore;
  final int consumedCount;
  final int consecutiveDroppedPages;

  PageProgress afterPage({
    required bool succeeded,
    required int returnedCount,
    required int newItemCount,
    int droppedCount = 0,
    int? pageSize,
    bool? serverHasMore,
    int? total,
    bool shortPageEndsList = false,
    int? nextConsumedCountOverride,
  }) {
    if (!succeeded || !hasMore) return this;

    final nextConsumedCount =
        nextConsumedCountOverride ?? consumedCount + returnedCount;
    final pageWasShort = shortPageEndsList &&
        serverHasMore != true &&
        pageSize != null &&
        returnedCount < pageSize;
    final totalReached = total != null && nextConsumedCount >= total;
    final fullyDroppedPage = returnedCount > 0 &&
        droppedCount == returnedCount &&
        (pageSize == null || returnedCount >= pageSize);
    final nextConsecutiveDroppedPages = newItemCount > 0
        ? 0
        : fullyDroppedPage
            ? consecutiveDroppedPages + 1
            : 0;
    final boundedDroppedProgress = fullyDroppedPage &&
        nextConsecutiveDroppedPages <= maxConsecutiveDroppedPages;
    final canContinue = returnedCount > 0 &&
        (newItemCount > 0 || boundedDroppedProgress) &&
        !pageWasShort &&
        serverHasMore != false &&
        !totalReached;

    return PageProgress(
      hasMore: canContinue,
      consumedCount: nextConsumedCount,
      consecutiveDroppedPages: nextConsecutiveDroppedPages,
    );
  }
}

/// Identifies the current request session for one paged list.
///
/// Refreshes and filter changes start a new session. Responses may update list
/// state only when their captured generation is still current.
class PageSession {
  int _generation = 0;
  bool _pendingLoadMore = false;

  int get current => _generation;

  int start() {
    _pendingLoadMore = false;
    return ++_generation;
  }

  void markLoadMorePending() => _pendingLoadMore = true;

  bool takePendingLoadMore() {
    final pending = _pendingLoadMore;
    _pendingLoadMore = false;
    return pending;
  }

  bool isCurrent(int generation) => generation == _generation;
}
