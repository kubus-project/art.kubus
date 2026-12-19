import 'dart:async';

import 'package:art_kubus/features/map/navigation/walking_navigation_models.dart';
import 'package:art_kubus/services/walking_location_service.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:geolocator/geolocator.dart';
import 'package:latlong2/latlong.dart';

/// Firefox never answers a geolocation request when the person dismisses the
/// permission prompt ("Not now" or closing it): neither callback runs. These
/// tests pin the behaviour that replaced an endless "Requesting location
/// access" state, plus the web-specific reading of the browser's answers.

final _fix = WalkingLocationFix(
  position: const LatLng(46.0569, 14.5057),
  accuracyMeters: 8,
  timestamp: DateTime(2026, 11, 21),
);

GeolocatorWalkingLocationService _service({
  required Future<LocationPermission> Function() check,
  required Future<LocationPermission> Function() request,
  bool isWeb = true,
  Future<WalkingLocationFix> Function()? fix,
  Duration promptTimeout = const Duration(milliseconds: 30),
}) =>
    GeolocatorWalkingLocationService(
      isWeb: isWeb,
      permissionPromptTimeout: promptTimeout,
      serviceEnabled: () async => true,
      checkPermission: check,
      requestPermission: request,
      liveFixLoader: fix ?? () async => _fix,
    );

void main() {
  test('Near verifies current permission before using a recent map fix',
      () async {
    var permission = LocationPermission.whileInUse;
    var fixes = 0;
    var prompts = 0;
    final service = _service(
      check: () async => permission,
      request: () async {
        prompts++;
        return permission;
      },
      fix: () async {
        fixes++;
        return _fix;
      },
    );
    expect((await service.nearbyPosition()).isAvailable, isTrue);
    for (final denied in [
      LocationPermission.deniedForever,
      LocationPermission.denied,
      LocationPermission.unableToDetermine
    ]) {
      permission = denied;
      expect((await service.nearbyPosition()).isAvailable, isFalse);
    }
    expect(fixes, 1);
    expect(prompts, 0);
  });

  group('dismissed permission prompt (Firefox)', () {
    test(
      'an unanswered request ends as "not allowed", not an endless wait',
      () async {
        final never = Completer<LocationPermission>();
        final service = _service(
          check: () async => LocationPermission.denied,
          request: () => never.future,
        );

        final result = await service.acquireLiveFix(requestPermission: true);

        expect(result.status, WalkingLocationAccessStatus.permissionDenied);
        expect(result.fix, isNull);
      },
    );

    test(
      'the next tap starts a new request instead of joining the dead one',
      () async {
        var requests = 0;
        final first = Completer<LocationPermission>();
        final service = _service(
          check: () async => LocationPermission.denied,
          request: () {
            requests += 1;
            return requests == 1
                ? first.future
                : Future<LocationPermission>.value(
                    LocationPermission.whileInUse,
                  );
          },
        );

        final dismissed = await service.acquireLiveFix(requestPermission: true);
        expect(dismissed.status, WalkingLocationAccessStatus.permissionDenied);

        final retry = await service.acquireLiveFix(requestPermission: true);
        expect(requests, 2);
        expect(retry.isAvailable, isTrue);
        expect(retry.fix, same(_fix));
      },
    );

    test('an answered prompt is not cut short by the timeout', () async {
      final answer = Completer<LocationPermission>();
      final service = _service(
        check: () async => LocationPermission.denied,
        request: () => answer.future,
        promptTimeout: const Duration(seconds: 5),
      );
      final pending = service.acquireLiveFix(requestPermission: true);
      await Future<void>.delayed(const Duration(milliseconds: 60));
      answer.complete(LocationPermission.whileInUse);
      expect((await pending).isAvailable, isTrue);
    });
  });

  group(
    'browser permission plugin reports every failure as denied forever',
    () {
      test(
        'the Permissions API still says "prompt": ask again later',
        () async {
          var checks = 0;
          final service = _service(
            check: () async {
              checks += 1;
              return LocationPermission.denied; // "prompt" before and after
            },
            request: () async => LocationPermission.deniedForever,
          );

          final result = await service.acquireLiveFix(requestPermission: true);

          expect(
            checks,
            2,
            reason: 'the browser is asked what it really decided',
          );
          expect(result.status, WalkingLocationAccessStatus.permissionDenied);
        },
      );

      test(
        'the browser really blocked the site: report it as blocked',
        () async {
          var checks = 0;
          final service = _service(
            check: () async => ++checks == 1
                ? LocationPermission.denied
                : LocationPermission.deniedForever,
            request: () async => LocationPermission.deniedForever,
          );

          final result = await service.acquireLiveFix(requestPermission: true);

          expect(
            result.status,
            WalkingLocationAccessStatus.permissionDeniedPermanently,
          );
        },
      );

      test('granted in the meantime proceeds to a live fix', () async {
        var checks = 0;
        final service = _service(
          check: () async => ++checks == 1
              ? LocationPermission.denied
              : LocationPermission.whileInUse,
          request: () async => LocationPermission.deniedForever,
        );

        final result = await service.acquireLiveFix(requestPermission: true);

        expect(result.isAvailable, isTrue);
      });

      test('native platforms keep the plugin answer untouched', () async {
        var checks = 0;
        final service = _service(
          isWeb: false,
          check: () async {
            checks += 1;
            return LocationPermission.denied;
          },
          request: () async => LocationPermission.deniedForever,
        );

        final result = await service.acquireLiveFix(requestPermission: true);

        expect(checks, 1);
        expect(
          result.status,
          WalkingLocationAccessStatus.permissionDeniedPermanently,
        );
      });
    },
  );

  group('browser without the Permissions API', () {
    test('a passive read never raises a prompt', () async {
      var requests = 0;
      var fixes = 0;
      final service = _service(
        check: () async => LocationPermission.unableToDetermine,
        request: () async {
          requests += 1;
          return LocationPermission.whileInUse;
        },
        fix: () async {
          fixes += 1;
          return _fix;
        },
      );

      final result = await service.acquireLiveFix(requestPermission: false);

      expect(result.status, WalkingLocationAccessStatus.permissionNotRequested);
      expect(requests, 0);
      expect(fixes, 0);
    });

    test('a failed request does not start a second prompt', () async {
      final service = _service(
        check: () async => LocationPermission.unableToDetermine,
        request: () async => LocationPermission.deniedForever,
        fix: () async => fail('a fix could reopen the permission prompt'),
      );

      final result = await service.acquireLiveFix(requestPermission: true);

      expect(result.status, WalkingLocationAccessStatus.permissionDenied);
    });

    test('an explicit request is bounded like any other prompt', () async {
      final never = Completer<LocationPermission>();
      final service = _service(
        check: () async => LocationPermission.unableToDetermine,
        request: () => never.future,
      );

      final result = await service.acquireLiveFix(requestPermission: true);

      expect(result.status, WalkingLocationAccessStatus.permissionDenied);
    });
  });

  group('errors raised while reading the fix', () {
    test(
      'a refusal after the check is blocked on web, denied on native',
      () async {
        for (final isWeb in <bool>[true, false]) {
          final service = _service(
            isWeb: isWeb,
            check: () async => LocationPermission.whileInUse,
            request: () async => LocationPermission.whileInUse,
            fix: () async => throw const PermissionDeniedException('no'),
          );
          final result = await service.acquireLiveFix(requestPermission: true);
          expect(
            result.status,
            isWeb
                ? WalkingLocationAccessStatus.permissionDeniedPermanently
                : WalkingLocationAccessStatus.permissionDenied,
          );
        }
      },
    );

    test(
      'location services switched off mid-request are reported as such',
      () async {
        final service = _service(
          check: () async => LocationPermission.whileInUse,
          request: () async => LocationPermission.whileInUse,
          fix: () async => throw const LocationServiceDisabledException(),
        );
        final result = await service.acquireLiveFix(requestPermission: true);
        expect(result.status, WalkingLocationAccessStatus.serviceDisabled);
      },
    );

    test('any other failure stays a generic "unavailable"', () async {
      final service = _service(
        check: () async => LocationPermission.whileInUse,
        request: () async => LocationPermission.whileInUse,
        fix: () async => throw StateError('position unavailable'),
      );
      final result = await service.acquireLiveFix(requestPermission: true);
      expect(
        result.status,
        WalkingLocationAccessStatus.liveLocationUnavailable,
      );
    });
  });
}
