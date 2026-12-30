import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:art_kubus/l10n/app_localizations.dart';
import '../config/config.dart';
import '../services/account_identity.dart';
import '../features/web3/web3_entry_gate.dart';
import '../utils/home/home_quick_action_executor.dart';
import '../utils/home/home_quick_action_models.dart';
import '../utils/home/home_quick_action_registry.dart';
import '../utils/kubus_labs_feature.dart';

@immutable
class ScreenDefinition {
  final NavigationScreenLabelKey labelKey;
  final IconData icon;
  final KubusLabsFeature? labsFeature;

  const ScreenDefinition({
    required this.labelKey,
    required this.icon,
    this.labsFeature,
  });
}

enum NavigationScreenLabelKey {
  createAr,
  exploreMap,
  community,
  profile,
  marketplace,
  wallet,
  events,
  kubusNode,
  analytics,
  settings,
  myStats,
  achievements,
  daoHub,
  artistStudio,
  institutionHub,
}

extension NavigationScreenLabelKeyX on NavigationScreenLabelKey {
  String resolve(AppLocalizations l10n) {
    switch (this) {
      case NavigationScreenLabelKey.createAr:
        return l10n.navigationScreenCreateAr;
      case NavigationScreenLabelKey.exploreMap:
        return l10n.navigationScreenExploreMap;
      case NavigationScreenLabelKey.community:
        return l10n.navigationScreenCommunity;
      case NavigationScreenLabelKey.profile:
        return l10n.navigationScreenProfile;
      case NavigationScreenLabelKey.marketplace:
        return l10n.navigationScreenMarketplace;
      case NavigationScreenLabelKey.wallet:
        return l10n.navigationScreenWallet;
      case NavigationScreenLabelKey.events:
        return l10n.mapMarkerTypeEvents;
      case NavigationScreenLabelKey.kubusNode:
        return l10n.kubusNodeEntryTitle;
      case NavigationScreenLabelKey.analytics:
        return l10n.navigationScreenAnalytics;
      case NavigationScreenLabelKey.settings:
        return l10n.navigationScreenSettings;
      case NavigationScreenLabelKey.myStats:
        return l10n.navigationScreenMyStats;
      case NavigationScreenLabelKey.achievements:
        return l10n.navigationScreenAchievements;
      case NavigationScreenLabelKey.daoHub:
        return l10n.navigationScreenDaoHub;
      case NavigationScreenLabelKey.artistStudio:
        return l10n.navigationScreenArtistStudio;
      case NavigationScreenLabelKey.institutionHub:
        return l10n.navigationScreenInstitutionHub;
    }
  }
}

@immutable
class QuickActionScreen {
  final String key;
  final NavigationScreenLabelKey labelKey;
  final IconData icon;
  final int visitCount;
  final KubusLabsFeature? labsFeature;

  const QuickActionScreen({
    required this.key,
    required this.labelKey,
    required this.icon,
    required this.visitCount,
    this.labsFeature,
  });
}

class NavigationProvider with ChangeNotifier {
  static const String _visitCountKey = 'screen_visit_counts';
  static const String _lastVisitKey = 'screen_last_visit_times';
  static const Duration _visitDecayDuration = Duration(hours: 24);
  static const Set<String> _web3VisitKeys = {
    'wallet',
    'marketplace',
    'dao_hub',
  };

  NavigationProvider() {
    AccountIdentity.addListener(_handleAccountIdentityChanged);
    AccountIdentity.addSessionStartListener(_handleAccountIdentityChanged);
  }

  String _heldAccountKey = AccountIdentity.accountKey;
  int _accountEpoch = 0;

  void _handleAccountIdentityChanged() {
    final previous = _heldAccountKey;
    _heldAccountKey = AccountIdentity.accountKey;
    // A session starting or a wallet linked to the same account keeps the
    // counts. The stored copy goes with the other per-account keys.
    if (previous.isEmpty || previous == _heldAccountKey) return;
    _accountEpoch += 1;
    _visitCounts.clear();
    _lastVisitTimes.clear();
    _pendingVisitCountDeltas.clear();
    _pendingLastVisitTimes.clear();
    _frequentScreens.clear();
    _storedVisitCountsLoaded = true;
    _storedVisitCountsReadFailed = false;
    notifyListeners();
  }

  @override
  void dispose() {
    AccountIdentity.removeListener(_handleAccountIdentityChanged);
    AccountIdentity.removeSessionStartListener(_handleAccountIdentityChanged);
    super.dispose();
  }

  Map<String, int> _visitCounts = {};
  Map<String, DateTime> _lastVisitTimes = {};
  // The first route can be visited before initialize finishes reading storage.
  final Map<String, int> _pendingVisitCountDeltas = {};
  final Map<String, DateTime> _pendingLastVisitTimes = {};
  List<String> _frequentScreens = [];
  Future<void>? _initializeFuture;
  bool _storedVisitCountsLoaded = false;
  bool _storedVisitCountsReadFailed = false;

  Map<String, int> get visitCounts => _visitCounts;
  List<String> get frequentScreens => _frequentScreens;

  // Screen definitions with their display names and navigation actions
  static final Map<String, ScreenDefinition> _allScreenDefinitions = {
    'ar': ScreenDefinition(
        labelKey: NavigationScreenLabelKey.createAr, icon: Icons.add_box),
    'map': ScreenDefinition(
        labelKey: NavigationScreenLabelKey.exploreMap, icon: Icons.explore),
    'community': ScreenDefinition(
        labelKey: NavigationScreenLabelKey.community, icon: Icons.people),
    'profile': ScreenDefinition(
        labelKey: NavigationScreenLabelKey.profile, icon: Icons.person),
    if (AppConfig.allowsDestination('marketplace') &&
        HomeQuickActionRegistry.contains('marketplace'))
      'marketplace': ScreenDefinition(
        labelKey: NavigationScreenLabelKey.marketplace,
        icon: KubusLabsFeature.marketplace.screenIcon,
        labsFeature: KubusLabsFeature.marketplace,
      ),
    if (AppConfig.allowsDestination('wallet') &&
        HomeQuickActionRegistry.contains('wallet'))
      'wallet': ScreenDefinition(
          labelKey: NavigationScreenLabelKey.wallet,
          icon: Icons.account_balance_wallet),
    'analytics': ScreenDefinition(
        labelKey: NavigationScreenLabelKey.analytics, icon: Icons.analytics),
    'settings': ScreenDefinition(
        labelKey: NavigationScreenLabelKey.settings, icon: Icons.settings),
    'stats': ScreenDefinition(
        labelKey: NavigationScreenLabelKey.myStats, icon: Icons.bar_chart),
    'achievements': ScreenDefinition(
        labelKey: NavigationScreenLabelKey.achievements,
        icon: Icons.emoji_events),
    if (AppConfig.allowsDestination('governance') &&
        HomeQuickActionRegistry.contains('dao_hub'))
      'dao_hub': ScreenDefinition(
        labelKey: NavigationScreenLabelKey.daoHub,
        icon: KubusLabsFeature.dao.screenIcon,
        labsFeature: KubusLabsFeature.dao,
      ),
    'events': ScreenDefinition(
      labelKey: NavigationScreenLabelKey.events,
      icon: Icons.event,
    ),
    if (!Web3EntryGate.enabled)
      'kubus_node': ScreenDefinition(
        labelKey: NavigationScreenLabelKey.kubusNode,
        icon: Icons.dns,
        labsFeature: KubusLabsFeature.node,
      ),
    'studio': ScreenDefinition(
        labelKey: NavigationScreenLabelKey.artistStudio, icon: Icons.palette),
    'institution_hub': ScreenDefinition(
        labelKey: NavigationScreenLabelKey.institutionHub,
        icon: Icons.location_city),
  };

  static Map<String, ScreenDefinition> get screenDefinitions {
    if (Web3EntryGate.enabled) return _allScreenDefinitions;
    return Map<String, ScreenDefinition>.unmodifiable(
      Map<String, ScreenDefinition>.fromEntries(
        _allScreenDefinitions.entries
            .where((entry) => AppConfig.allowsDestination(entry.key))
            .where((entry) => Web3EntryGate.canShowScreenKey(entry.key))
            .where((entry) => entry.value.labsFeature?.isAvailable != false),
      ),
    );
  }

  Future<void> initialize() => _initializeFuture ??= _initialize();

  Future<void> _initialize() async {
    await _loadVisitCounts();
    if (_storedVisitCountsLoaded) {
      await _applyVisitDecay();
    }
    _updateFrequentScreens();
  }

  /// Apply decay to visit counts - decrement counts for visits older than 24h
  Future<void> _applyVisitDecay() async {
    final now = DateTime.now();
    final keysToDecay = <String>[];

    for (final entry in _lastVisitTimes.entries) {
      if (!HomeQuickActionRegistry.contains(entry.key)) continue;
      final timeSinceVisit = now.difference(entry.value);
      if (timeSinceVisit > _visitDecayDuration) {
        keysToDecay.add(entry.key);
      }
    }

    for (final key in keysToDecay) {
      final currentCount = _visitCounts[key] ?? 0;
      if (currentCount > 0) {
        // Decay by 1 for each 24h period elapsed
        final periodsElapsed =
            now.difference(_lastVisitTimes[key]!).inHours ~/ 24;
        final newCount = (currentCount - periodsElapsed).clamp(0, currentCount);
        if (newCount <= 0) {
          _visitCounts.remove(key);
          _lastVisitTimes.remove(key);
        } else {
          _visitCounts[key] = newCount;
        }
      }
    }

    await _saveVisitCounts();
  }

  Future<void> _loadVisitCounts() async {
    final epoch = _accountEpoch;
    try {
      final prefs = await SharedPreferences.getInstance();
      if (epoch != _accountEpoch) return;

      // Load visit counts
      final loadedVisitCounts = <String, int>{};
      final visitCountsJson = prefs.getString(_visitCountKey);
      if (visitCountsJson != null) {
        visitCountsJson.split(',').forEach((entry) {
          final parts = entry.split(':');
          if (parts.length == 2) {
            loadedVisitCounts[parts[0]] = int.tryParse(parts[1]) ?? 0;
          }
        });
      }

      // Load last visit times
      final loadedLastVisitTimes = <String, DateTime>{};
      final lastVisitJson = prefs.getString(_lastVisitKey);
      if (lastVisitJson != null) {
        lastVisitJson.split(',').forEach((entry) {
          final parts = entry.split(':');
          if (parts.length == 2) {
            final timestamp = int.tryParse(parts[1]);
            if (timestamp != null) {
              loadedLastVisitTimes[parts[0]] =
                  DateTime.fromMillisecondsSinceEpoch(timestamp);
            }
          }
        });
      }

      _visitCounts = loadedVisitCounts;
      for (final entry in _pendingVisitCountDeltas.entries) {
        _visitCounts[entry.key] = (_visitCounts[entry.key] ?? 0) + entry.value;
      }
      _lastVisitTimes = loadedLastVisitTimes..addAll(_pendingLastVisitTimes);
      _pendingVisitCountDeltas.clear();
      _pendingLastVisitTimes.clear();
      _dropStoreWeb3VisitData();
      _storedVisitCountsLoaded = true;
    } catch (_) {
      if (epoch == _accountEpoch) _storedVisitCountsReadFailed = true;
    }
  }

  void _dropStoreWeb3VisitData() {
    if (AppConfig.web3Enabled) return;
    _visitCounts.removeWhere((key, _) => _web3VisitKeys.contains(key));
    _lastVisitTimes.removeWhere((key, _) => _web3VisitKeys.contains(key));
  }

  Future<void> _saveVisitCounts() async {
    // Never persist a partial view when the stored values are still loading.
    if (!_storedVisitCountsLoaded || _storedVisitCountsReadFailed) return;

    try {
      _dropStoreWeb3VisitData();
      final prefs = await SharedPreferences.getInstance();

      // Save visit counts
      final visitCountsString = _visitCounts.entries
          .map((entry) => '${entry.key}:${entry.value}')
          .join(',');
      await _storeOrRemove(prefs, _visitCountKey, visitCountsString);

      // Save last visit times
      final lastVisitString = _lastVisitTimes.entries
          .map((entry) => '${entry.key}:${entry.value.millisecondsSinceEpoch}')
          .join(',');
      await _storeOrRemove(prefs, _lastVisitKey, lastVisitString);
    } catch (e) {
      // Handle error silently
    }
  }

  static Future<bool> _storeOrRemove(
          SharedPreferences prefs, String key, String value) =>
      value.isEmpty ? prefs.remove(key) : prefs.setString(key, value);

  /// Clear all visit data - useful for resetting quick actions
  Future<void> clearVisitData() async {
    _visitCounts.clear();
    _lastVisitTimes.clear();
    _frequentScreens.clear();

    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.remove(_visitCountKey);
      await prefs.remove(_lastVisitKey);
    } catch (e) {
      // Handle error silently
    }

    notifyListeners();
  }

  void trackScreenVisit(String screenKey) {
    if (screenDefinitions.containsKey(screenKey) &&
        AppConfig.allowsDestination(screenKey) &&
        HomeQuickActionRegistry.contains(screenKey)) {
      _visitCounts[screenKey] = (_visitCounts[screenKey] ?? 0) + 1;
      final visitedAt = DateTime.now();
      _lastVisitTimes[screenKey] = visitedAt;
      if (!_storedVisitCountsLoaded) {
        _pendingVisitCountDeltas.update(
          screenKey,
          (count) => count + 1,
          ifAbsent: () => 1,
        );
        _pendingLastVisitTimes[screenKey] = visitedAt;
      }
      _updateFrequentScreens();
      _saveVisitCounts();
      notifyListeners();
    }
  }

  void _updateFrequentScreens() {
    // Sort screens by MOST RECENT visit time (not by count)
    final sortedEntries = _lastVisitTimes.entries.toList()
      ..sort((a, b) => b.value.compareTo(a.value)); // Most recent first

    _frequentScreens = sortedEntries
        .map((entry) => entry.key)
        .where(AppConfig.allowsDestination)
        .where(HomeQuickActionRegistry.contains)
        .where(screenDefinitions.containsKey)
        .take(4)
        .toList();

    // If we don't have enough recent screens, fill with defaults
    final defaultScreens = ['ar', 'map', 'community', 'profile'];
    for (String defaultScreen in defaultScreens) {
      if (_frequentScreens.length < 4 &&
          !_frequentScreens.contains(defaultScreen)) {
        _frequentScreens.add(defaultScreen);
      }
    }

    // Ensure we have exactly 4 screens
    _frequentScreens = _frequentScreens.take(4).toList();
  }

  List<QuickActionScreen> getFrequentScreensData() {
    return _frequentScreens
        .where((key) => screenDefinitions.containsKey(key))
        .map((screenKey) {
      final definition = screenDefinitions[screenKey]!;
      return QuickActionScreen(
        key: screenKey,
        labelKey: definition.labelKey,
        icon: definition.icon,
        visitCount: _visitCounts[screenKey] ?? 0,
        labsFeature: definition.labsFeature,
      );
    }).toList();
  }

  /// Return only visited screens as quick actions, sorted by most recent.
  /// Cards only appear once you visit them, and disappear after 24h of inactivity.
  List<QuickActionScreen> getQuickActionScreens({int maxItems = 12}) {
    // Only include screens that have been visited (have visit count > 0)
    final visitedScreens = _visitCounts.entries
        .where((e) =>
            e.value > 0 &&
            AppConfig.allowsDestination(e.key) &&
            screenDefinitions.containsKey(e.key) &&
            HomeQuickActionRegistry.contains(e.key))
        .map((e) => e.key)
        .toList();

    // Sort by most recent visit time
    visitedScreens.sort((a, b) {
      final aTime =
          _lastVisitTimes[a] ?? DateTime.fromMillisecondsSinceEpoch(0);
      final bTime =
          _lastVisitTimes[b] ?? DateTime.fromMillisecondsSinceEpoch(0);
      return bTime.compareTo(aTime);
    });

    return visitedScreens.take(maxItems).map((key) {
      final definition = screenDefinitions[key]!;
      return QuickActionScreen(
        key: key,
        labelKey: definition.labelKey,
        icon: definition.icon,
        visitCount: _visitCounts[key] ?? 0,
        labsFeature: definition.labsFeature,
      );
    }).toList();
  }

  bool isKnownQuickActionKey(String key) {
    return HomeQuickActionRegistry.contains(key);
  }

  @Deprecated(
    'Use HomeQuickActionExecutor.execute instead; legacy calls now route tab '
    'actions through shell entry aliases when needed.',
  )
  Future<bool> navigateToScreen(BuildContext context, String screenKey) {
    return HomeQuickActionExecutor.execute(
      context,
      screenKey,
      source: HomeQuickActionSurface.legacyProvider,
    );
  }
}
