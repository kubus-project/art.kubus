import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

enum PlatformCapability {
  camera,
  nfc,
  ar,
  gps,
  biometrics,
  notifications,
  fileSystem,
  bluetooth,
  vibration,
  orientation,
  background,
}

enum PlatformType {
  web,
  android,
  ios,
  windows,
  macos,
  linux,
  fuchsia,
}

class PlatformProvider with ChangeNotifier {
  static final PlatformProvider _instance = PlatformProvider._internal();
  factory PlatformProvider() => _instance;
  PlatformProvider._internal();

  // Platform detection
  PlatformType get currentPlatform {
    // Avoid early-return patterns that can produce "unreachable code after return"
    // warnings in the generated JS for debug web builds.
    PlatformType platform = PlatformType.web;

    if (!kIsWeb) {
      final target = defaultTargetPlatform;
      if (target == TargetPlatform.android) {
        platform = PlatformType.android;
      } else if (target == TargetPlatform.iOS) {
        platform = PlatformType.ios;
      } else if (target == TargetPlatform.windows) {
        platform = PlatformType.windows;
      } else if (target == TargetPlatform.macOS) {
        platform = PlatformType.macos;
      } else if (target == TargetPlatform.linux) {
        platform = PlatformType.linux;
      } else if (target == TargetPlatform.fuchsia) {
        platform = PlatformType.fuchsia;
      }
    }

    return platform;
  }

  // Platform categories
  bool get isMobile =>
      currentPlatform == PlatformType.android ||
      currentPlatform == PlatformType.ios;
  bool get isDesktop =>
      currentPlatform == PlatformType.windows ||
      currentPlatform == PlatformType.macos ||
      currentPlatform == PlatformType.linux;
  bool get isWeb => currentPlatform == PlatformType.web;

  // Capability checks
  Map<PlatformCapability, bool> get capabilities {
    switch (currentPlatform) {
      case PlatformType.android:
      case PlatformType.ios:
      case PlatformType.fuchsia:
        return _mobileCapabilities;
      case PlatformType.windows:
      case PlatformType.macos:
        return _desktopCapabilities;
      case PlatformType.linux:
        return {
          PlatformCapability.camera: true,
          PlatformCapability.nfc: false,
          PlatformCapability.ar: false,
          PlatformCapability.gps: false,
          PlatformCapability.biometrics: false,
          PlatformCapability.notifications: true,
          PlatformCapability.fileSystem: true,
          PlatformCapability.bluetooth: true,
          PlatformCapability.vibration: false,
          PlatformCapability.orientation: false,
          PlatformCapability.background: true,
        };
      case PlatformType.web:
        return {
          PlatformCapability.camera:
              false, // Could be true with WebRTC but QR scanner package doesn't support it
          PlatformCapability.nfc: false,
          PlatformCapability.ar: false,
          PlatformCapability.gps: true, // Web geolocation API
          PlatformCapability.biometrics: false,
          PlatformCapability.notifications: true, // Web notifications
          PlatformCapability.fileSystem: false, // Limited access
          PlatformCapability.bluetooth: false,
          PlatformCapability.vibration: false,
          PlatformCapability.orientation: false,
          PlatformCapability.background: false,
        };
    }
  }

  Map<PlatformCapability, bool> get _mobileCapabilities => {
        PlatformCapability.camera: true,
        PlatformCapability.nfc: true,
        PlatformCapability.ar: true,
        PlatformCapability.gps: true,
        PlatformCapability.biometrics: true,
        PlatformCapability.notifications: true,
        PlatformCapability.fileSystem: true,
        PlatformCapability.bluetooth: true,
        PlatformCapability.vibration: true,
        PlatformCapability.orientation: true,
        PlatformCapability.background: true,
      };

  Map<PlatformCapability, bool> get _desktopCapabilities => {
        PlatformCapability.camera: true,
        PlatformCapability.nfc: false,
        PlatformCapability.ar: false,
        PlatformCapability.gps: false,
        PlatformCapability.biometrics: true,
        PlatformCapability.notifications: true,
        PlatformCapability.fileSystem: true,
        PlatformCapability.bluetooth: true,
        PlatformCapability.vibration: false,
        PlatformCapability.orientation: false,
        PlatformCapability.background: true,
      };

  // Convenience methods for specific capabilities
  bool get hasCamera => capabilities[PlatformCapability.camera] ?? false;
  bool get hasAR => capabilities[PlatformCapability.ar] ?? false;

  // Feature-specific helpers
  bool get supportsQRScanning => hasCamera && !isWeb;
  bool get supportsARFeatures => hasAR && isMobile;
// WalletConnect works better on mobile/desktop
// All platforms support clipboard

  // Platform-specific UI helpers

  // Responsive breakpoints

  // Platform-specific messages

  // Platform-specific icons
  IconData getQRScannerIcon() {
    if (supportsQRScanning) return Icons.qr_code_scanner;
    return Icons.qr_code_scanner_outlined; // Grayed out version
  }

  // Platform-specific colors

  // Debug info

  @override
  String toString() => 'PlatformProvider(${currentPlatform.toString()})';
}
