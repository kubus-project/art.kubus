/// Progress for one server-paged list during its current filter session.
///
/// A server total can end paging sooner, but cannot keep an otherwise exhausted
/// list alive. Request failures leave this value untouched so callers can retry.
class PageProgress {
  const PageProgress({this.hasMore = true, this.consumedCount = 0});

  final bool hasMore;
  final int consumedCount;

  PageProgress afterPage({
    required bool succeeded,
    required int returnedCount,
    required int newItemCount,
    int? pageSize,
    bool? serverHasMore,
    int? total,
  }) {
    if (!succeeded || !hasMore) return this;

    final nextConsumedCount = consumedCount + returnedCount;
    final pageWasShort = pageSize != null && returnedCount < pageSize;
    final totalReached = total != null && nextConsumedCount >= total;
    final canContinue = returnedCount > 0 &&
        newItemCount > 0 &&
        !pageWasShort &&
        serverHasMore != false &&
        !totalReached;

    return PageProgress(
      hasMore: canContinue,
      consumedCount: nextConsumedCount,
    );
  }
}
