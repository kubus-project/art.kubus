/// Non-web implementation: there is no browser history to step.
void stepBrowserHistoryBack(int count) {}

/// Non-web implementation: browser entries carry no state.
Object? currentBrowserHistoryState() => null;
