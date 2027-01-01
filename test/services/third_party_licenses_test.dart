import 'package:art_kubus/services/third_party_licenses.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('native and spatial viewer notices reach the in-app licence registry',
      () async {
    resetSpatialViewerLicenseRegistrationForTest();
    resetAndroidArLicenseRegistrationForTest();
    registerSpatialViewerLicenses();
    registerSpatialViewerLicenses(); // idempotent
    registerAndroidArLicenses();
    registerAndroidArLicenses(); // idempotent
    final spatialEntries = await LicenseRegistry.licenses
        .where((e) => e.packages.contains('@sparkjsdev/spark'))
        .toList();
    expect(spatialEntries, hasLength(1));
    final spatialText =
        spatialEntries.single.paragraphs.map((p) => p.text).join('\n');
    // Spark, three.js and fflate holders, and the Rust crate list, from the real asset.
    expect(spatialEntries.single.packages,
        containsAll(spatialViewerLicensePackages));
    expect(spatialText, contains('WORLD LABS TECHNOLOGIES'));
    expect(spatialText, contains('three.js authors'));
    expect(spatialText, contains('Arjun Barrett'));
    expect(spatialText,
        contains('Rust crates compiled into the WebAssembly module'));
    expect(spatialText, contains('Permission is hereby granted'));

    final arEntries = await LicenseRegistry.licenses
        .where((e) => e.packages.contains('SceneView 4.88.0'))
        .toList();
    expect(arEntries, hasLength(1));
    expect(arEntries.single.packages, containsAll(androidArLicensePackages));
    final arText = arEntries.single.paragraphs.map((p) => p.text).join('\n');
    expect(arText, contains('Filament 1.77.3'));
    expect(arText, contains('ARCore 1.57.0'));
    expect(arText, contains('Apache License'));
  });
}
