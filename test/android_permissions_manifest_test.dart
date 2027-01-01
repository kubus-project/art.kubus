import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:xml/xml.dart';

/// Play treats broad storage access as a restricted capability. The app picks
/// files through system pickers and shares from its cache, so it must not ask
/// for it. These checks keep the source manifest honest; the merged release
/// manifest is checked by the Android release compile job.
void main() {
  late XmlDocument manifest;

  setUpAll(() {
    manifest = XmlDocument.parse(
        File('android/app/src/main/AndroidManifest.xml').readAsStringSync());
  });

  Iterable<XmlElement> permissions() =>
      manifest.findAllElements('uses-permission');

  String? name(XmlElement e) => e.getAttribute('name',
      namespace: 'http://schemas.android.com/apk/res/android');

  test('no all-files access and no legacy write access', () {
    final names = permissions().map(name).toSet();
    expect(
        names, isNot(contains('android.permission.MANAGE_EXTERNAL_STORAGE')));
    expect(names, isNot(contains('android.permission.WRITE_EXTERNAL_STORAGE')));
  });

  test('legacy external storage mode is not requested', () {
    final application = manifest.findAllElements('application').single;
    expect(
      application.getAttribute('requestLegacyExternalStorage',
          namespace: 'http://schemas.android.com/apk/res/android'),
      isNull,
    );
  });

  test('read access to external storage is limited to API 32 and older', () {
    final read = permissions()
        .where((e) => name(e) == 'android.permission.READ_EXTERNAL_STORAGE');
    for (final e in read) {
      expect(
        e.getAttribute('maxSdkVersion',
            namespace: 'http://schemas.android.com/apk/res/android'),
        '32',
      );
    }
  });

  test('OpenGL ES 3.0 is optional even though the AR plugin requires it', () {
    final feature = manifest.findAllElements('uses-feature').singleWhere(
          (element) =>
              element.getAttribute('glEsVersion',
                  namespace: 'http://schemas.android.com/apk/res/android') ==
              '0x00030000',
        );
    expect(
      feature.getAttribute('required',
          namespace: 'http://schemas.android.com/apk/res/android'),
      'false',
    );
    expect(
      feature.getAttribute('replace',
          namespace: 'http://schemas.android.com/tools'),
      'android:required',
    );
  });

  test('no camera, microphone, bluetooth or place finder is a condition', () {
    for (final path in [
      'android/app/src/main/AndroidManifest.xml',
      'native/store_profile/android/app/src/main/AndroidManifest.xml',
    ]) {
      final features = {
        for (final element in XmlDocument.parse(File(path).readAsStringSync())
            .findAllElements('uses-feature'))
          name(element): element,
      };
      for (final part in [
        'camera.any',
        'camera.ar',
        'microphone',
        'bluetooth',
        'location',
      ]) {
        final feature = features['android.hardware.$part'];
        expect(
          feature?.getAttribute('required',
              namespace: 'http://schemas.android.com/apk/res/android'),
          'false',
          reason: '$part in $path',
        );
        // The camera libraries ask for these two themselves.
        if (part.startsWith('camera.')) {
          expect(
            feature?.getAttribute('replace',
                namespace: 'http://schemas.android.com/tools'),
            'android:required',
            reason: '$part in $path',
          );
        }
      }
    }
  });

  test('identity and platform requirements are unchanged', () {
    final gradle = File('android/app/build.gradle').readAsStringSync();
    expect(gradle, contains('applicationId = "com.art.kubus"'));
    expect(gradle, contains('targetSdk = 36'));
  });
}
