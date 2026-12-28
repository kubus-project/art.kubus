import 'dart:ui_web' as ui_web;

/// Web implementation: the same `history.go` the Back button performs.
void stepBrowserHistoryBack(int count) {
  ui_web.urlStrategy?.go(-count);
}

/// Web implementation: the state the Router stored with the current entry.
Object? currentBrowserHistoryState() => ui_web.urlStrategy?.getState();
