import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// What a sign-in says about the device it comes from, so the server can tell a
/// new one from one it knows. The id is never logged, tracked or shown.
class DeviceIdentity {
  const DeviceIdentity({required this.id, required this.platform});

  final String id;
  final String platform;

  Map<String, String> toJson() => {'id': id, 'platform': platform};
}

class DeviceIdentityService {
  DeviceIdentityService({
    Future<SharedPreferences> Function()? preferences,
    FlutterSecureStorage? secureStorage,
  })  : _preferences = preferences ?? SharedPreferences.getInstance,
        _secure = secureStorage ?? const FlutterSecureStorage();

  static DeviceIdentityService instance = DeviceIdentityService();

  /// Kept across sign-outs, gone after a reset or a closed account. Preferences everywhere but on iOS, where they
  /// travel to a new phone in a backup: there it is a keychain item of this
  /// device only.
  static const String storageKey = 'sign_in_device_id_v1';

  static final RegExp _form = RegExp(r'^[0-9a-f]{32}$');

  static const IOSOptions _thisDeviceOnly =
      IOSOptions(accessibility: KeychainAccessibility.first_unlock_this_device);

  final Future<SharedPreferences> Function() _preferences;
  final FlutterSecureStorage _secure;
  Future<String?>? _pending;

  /// Null when the id cannot be stored. The sign-in then goes on without it: a
  /// new id for every attempt would mail the person each time.
  Future<DeviceIdentity?> current() async {
    final platform = _platform;
    if (platform == null) return null;
    // Calls at the same moment share one read and write.
    final id = await (_pending ??= (platform == 'ios'
            ? _readOrCreateInKeychain()
            : _readOrCreate()
                .timeout(const Duration(seconds: 3), onTimeout: () => null))
        .whenComplete(() => _pending = null));
    return id == null ? null : DeviceIdentity(id: id, platform: platform);
  }

  /// For "Reset app" and account closure. Clearing the preferences already
  /// forgets the id except on iOS, where it is in the keychain. A failure
  /// there never stops the reset.
  Future<void> forget() async {
    if (_platform != 'ios') return;
    try {
      await _secure
          .delete(key: storageKey, iOptions: _thisDeviceOnly)
          .timeout(const Duration(seconds: 3));
    } catch (_) {
      // Reset and closure continue if keychain deletion fails.
    }
  }

  /// For a delayed closure confirmation, forget only the iOS id captured by
  /// that local operation. A later account or a replacement id stays intact.
  Future<void> forgetIfCurrent(
    String expectedId, {
    bool Function()? isCurrent,
  }) async {
    if (_platform != 'ios' || expectedId.isEmpty) return;
    try {
      final current = await _secure
          .read(key: storageKey, iOptions: _thisDeviceOnly)
          .timeout(const Duration(seconds: 3));
      if (current != expectedId || !(isCurrent?.call() ?? true)) return;
      await _secure
          .delete(key: storageKey, iOptions: _thisDeviceOnly)
          .timeout(const Duration(seconds: 3));
    } catch (_) {
      // Closure cleanup continues if a keychain step fails.
    }
  }

  Future<String?> _readOrCreate() async {
    try {
      final prefs = await _preferences();
      final stored = prefs.getString(storageKey);
      if (stored != null && _form.hasMatch(stored)) return stored;
      final id = _newId();
      return await prefs.setString(storageKey, id) ? id : null;
    } catch (_) {
      return null;
    }
  }

  /// A keychain that fails or does not answer gives no id: a sign-in never
  /// waits for it, and the id never falls back to a place a backup copies.
  Future<String?> _readOrCreateInKeychain() async {
    Future<String?> read() async {
      final kept =
          await _secure.read(key: storageKey, iOptions: _thisDeviceOnly);
      final prefs = await _preferences();
      final earlier = prefs.getString(storageKey);
      var id = kept;
      if (id == null || !_form.hasMatch(id)) {
        // An id kept in preferences before moves here once.
        id = earlier != null && _form.hasMatch(earlier) ? earlier : _newId();
        await _secure.write(
            key: storageKey, value: id, iOptions: _thisDeviceOnly);
      }
      if (earlier != null) await prefs.remove(storageKey);
      return id;
    }

    try {
      return await read().timeout(const Duration(seconds: 3));
    } catch (_) {
      return null;
    }
  }

  static String _newId() {
    final random = Random.secure();
    return List.generate(
            16, (_) => random.nextInt(256).toRadixString(16).padLeft(2, '0'))
        .join();
  }

  static String? get _platform {
    if (kIsWeb) return 'web';
    return switch (defaultTargetPlatform) {
      TargetPlatform.android => 'android',
      TargetPlatform.iOS => 'ios',
      TargetPlatform.windows => 'windows',
      TargetPlatform.macOS => 'macos',
      TargetPlatform.linux => 'linux',
      TargetPlatform.fuchsia => null,
    };
  }
}
