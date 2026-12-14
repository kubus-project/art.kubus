/// Keeps the owner-selected default feed aligned with profile hydration while
/// preserving a deliberate Discover choice made before a live session's
/// profile arrives.
class CommunityFeedOwnerSelection {
  bool _profileHydrationPending = false;
  bool _manualDiscoverDuringHydration = false;

  void reset({required bool profileHydrationPending}) {
    _profileHydrationPending = profileHydrationPending;
    _manualDiscoverDuringHydration = false;
  }

  void recordManualDiscoverSelection() {
    if (_profileHydrationPending) _manualDiscoverDuringHydration = true;
  }

  /// Returns true when the reader's Discover choice should be preserved, false
  /// when the owner's default should be applied, or null while no pending
  /// profile-hydration phase has just settled.
  bool? settleHydration({
    required bool isSignedIn,
    required bool profileHydrationPending,
  }) {
    if (profileHydrationPending) {
      _profileHydrationPending = true;
      return null;
    }
    if (!_profileHydrationPending) return null;
    final preserveDiscover = isSignedIn && _manualDiscoverDuringHydration;
    _profileHydrationPending = false;
    _manualDiscoverDuringHydration = false;
    return preserveDiscover;
  }
}
