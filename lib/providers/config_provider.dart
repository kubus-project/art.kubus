import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../services/telemetry/optional_analytics_consent.dart';

/// Configuration provider that manages app-wide settings
/// Loads settings from SharedPreferences and provides reactive updates
class ConfigProvider extends ChangeNotifier {
  ConfigProvider({OptionalAnalyticsConsent? analyticsConsent})
      : _analyticsConsent =
            analyticsConsent ?? OptionalAnalyticsConsent.instance {
    _enableAnalytics = _analyticsConsent.granted;
    _analyticsConsent.addListener(_onAnalyticsConsentChanged);
  }

  final OptionalAnalyticsConsent _analyticsConsent;

  void _onAnalyticsConsentChanged() {
    final next = _analyticsConsent.granted;
    if (_enableAnalytics == next) return;
    _enableAnalytics = next;
    notifyListeners();
  }

  @override
  void dispose() {
    _analyticsConsent.removeListener(_onAnalyticsConsentChanged);
    super.dispose();
  }

  // Default values (fallback if no preferences exist)
  bool _enableAnalytics = false;

  // Getters
  bool get analyticsChoiceStored => _analyticsConsent.choiceStored;
  bool get enableAnalytics => _enableAnalytics;

  /// Initialize the provider by loading settings from SharedPreferences
  Future<void> initialize() async {
    await _loadSettings();
  }

  /// Load all settings from SharedPreferences
  Future<void> _loadSettings() async {
    await _analyticsConsent.refresh();
    try {
      final prefs = await SharedPreferences.getInstance();

      _enableAnalytics = _analyticsConsent.granted;
      // Keys nothing reads: a device that still has them is cleaned.
      await prefs.remove('analytics');
      await prefs.remove('crashReporting');
      await prefs.remove('serverVersion');
      await prefs.remove('serverVersionFetchedAtMs');

      notifyListeners();
    } catch (e) {
      if (kDebugMode) {
        debugPrint('Error loading config settings: $e');
      }
      // A failed preference load never restores a historical opt-in.
      await _analyticsConsent.setGranted(false);
    }
  }

  /// Update analytics setting
  Future<void> setEnableAnalytics(bool value) async {
    await _analyticsConsent.setGranted(value);
    _onAnalyticsConsentChanged();
  }
}
