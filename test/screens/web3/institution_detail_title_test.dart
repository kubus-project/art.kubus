import 'dart:convert';

import 'package:art_kubus/screens/desktop/desktop_shell_scope.dart';
import 'package:art_kubus/providers/map_deep_link_provider.dart';
import 'package:provider/provider.dart';
import 'package:art_kubus/screens/web3/institution/institution_detail_screen.dart';
import 'package:art_kubus/services/backend_api_service.dart';
import 'package:art_kubus/services/http_client_factory.dart';
import 'package:art_kubus/widgets/common/kubus_cached_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../support/product_surface_harness.dart';
import '../../support/profile_image_http_fixture.dart';

const _validAuthToken = 'eyJhbGciOiJIUzI1NiIsInR5cCI6IkpXVCJ9.'
    'eyJleHAiOjQ3MzM4NTYwMDAsIndhbGxldEFkZHJlc3MiOiJXYWxsZXRUZXN0MTExMTExMTExMTExMTExMTExMTExMTExMTExMSJ9.'
    'signature';

const _institutionName = 'Kubus Gallery';

Map<String, Object?> _institutionPayload() => {
      'id': 'inst-1',
      'name': _institutionName,
      'description': 'A gallery for one-title checks.',
      'type': 'gallery',
      'address': 'Main Street',
      'latitude': 46.0511,
      'longitude': 14.5051,
      'contactEmail': 'hello@example.com',
      'website': 'https://example.com',
      'imageUrls': <String>[],
      'stats': {
        'totalVisitors': 0,
        'activeEvents': 0,
        'artworkViews': 0,
        'revenue': 0,
        'visitorGrowth': 0,
        'revenueGrowth': 0,
      },
      'isVerified': true,
      'createdAt': '2026-07-01T10:00:00.000Z',
    };

http.Response _json(Object body) => http.Response(
      jsonEncode(body),
      200,
      headers: const <String, String>{'content-type': 'application/json'},
    );

DesktopShellScope _shell(Widget child) => DesktopShellScope(
      pushScreen: (_) {},
      popScreen: () {},
      navigateToRoute: (_) {},
      openNotifications: () {},
      openFunctionsPanel: (_, {Widget? content}) {},
      setFunctionsPanelContent: (_) {},
      closeFunctionsPanel: () {},
      canPop: true,
      child: child,
    );

Future<List<String>> _pump(
  WidgetTester tester, {
  required Size size,
  required Widget child,
}) async {
  final prior = FlutterError.onError;
  final errors = await pumpProductSurface(tester, size: size, child: child);
  FlutterError.onError = prior;
  return errors;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    BackendApiService().setAuthTokenForTesting(_validAuthToken);
    BackendApiService().setHttpClient(MockClient((request) async {
      if (request.url.path == '/api/institutions') {
        return _json({
          'success': true,
          'institutions': [_institutionPayload()],
        });
      }
      if (request.url.path == '/api/events') {
        return _json({
          'success': true,
          'data': {'events': <Object>[]},
        });
      }
      return _json({'success': true, 'data': <String, Object?>{}});
    }));
  });

  tearDown(() {
    BackendApiService().setAuthTokenForTesting(null);
    BackendApiService().setHttpClient(createPlatformHttpClient());
  });

  testWidgets('standalone phone keeps the name only in the identity plate',
      (tester) async {
    final renderErrors = await _pump(
      tester,
      size: const Size(390, 2400),
      child: const InstitutionDetailScreen(institutionId: 'inst-1'),
    );
    await tester.pumpAndSettle();
    expect(renderErrors, isEmpty);

    expect(find.text(_institutionName), findsOneWidget);
    // Packet 3.1: the page draws its own island, so no app bar titles it twice.
    expect(find.byType(AppBar), findsNothing);
  });

  testWidgets('cover and profile images retain separate roles', (tester) async {
    BackendApiService().setHttpClient(MockClient((request) async {
      if (request.url.path == '/api/institutions') {
        return _json({
          'success': true,
          'institutions': [
            {
              ..._institutionPayload(),
              'coverImageUrl': 'https://example.com/cover.jpg',
              'logoUrl': 'https://example.com/logo.jpg',
              'disciplines': [
                {
                  'code': 'painting',
                  'labelEn': 'Painting',
                  'labelSl': 'Slikarstvo'
                },
              ],
            },
          ],
        });
      }
      if (request.url.path == '/api/events') {
        return _json({
          'success': true,
          'data': {'events': <Object>[]}
        });
      }
      return _json({'success': true, 'data': <String, Object?>{}});
    }));
    final pictures = ProfileImageHttpFixture();
    final previousImageClient = debugNetworkImageHttpClientProvider;
    addTearDown(() {
      debugNetworkImageHttpClientProvider = previousImageClient;
    });
    await tester.runAsync(() async {
      final bytes = await pictures.imageBytes(width: 960, height: 720);
      pictures.registerImage('cover.jpg', bytes);
      pictures.registerImage('logo.jpg', bytes);
      pictures.registerImage('proxy', bytes);
    });
    debugNetworkImageHttpClientProvider = () => pictures.createHttpClient(null);
    await _pump(
      tester,
      size: const Size(390, 2400),
      child: const InstitutionDetailScreen(institutionId: 'inst-1'),
    );
    for (var i = 0; i < 8; i++) {
      await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 30)));
      await tester.pump(const Duration(milliseconds: 500));
    }
    final cover = tester.widget<KubusCachedImage>(find.descendant(
      of: find.byKey(const ValueKey<String>('record-opening-picture')),
      matching: find.byType(KubusCachedImage),
    ));
    // A credited logo lives outside the profile picture.
    final profile = tester.widget<KubusCachedImage>(find.descendant(
      of: find.byKey(const ValueKey('institution-logo-mark')),
      matching: find.byType(KubusCachedImage),
    ));
    expect(profile.fit, BoxFit.contain);
    expect(cover.fit, BoxFit.cover);
    expect(cover.alignment, const Alignment(0, -.3));
    expect(cover.imageUrl, 'https://example.com/cover.jpg');
    expect(profile.imageUrl, 'https://example.com/logo.jpg');
    // R77: the site is the second action of the opening, named Website.
    final website = find.byKey(const ValueKey('institution-website-action'));
    expect(find.descendant(of: website, matching: find.text('Website')),
        findsOneWidget);
    expect(find.text('Painting'), findsOneWidget);
    debugNetworkImageHttpClientProvider = previousImageClient;
  });

  testWidgets(
      'logo-only profile separates logo, local portrait and local cover',
      (tester) async {
    BackendApiService().setHttpClient(MockClient((request) async {
      if (request.url.path == '/api/institutions') {
        return _json({
          'success': true,
          'institutions': [
            {
              ..._institutionPayload(),
              'logoUrl': 'https://example.com/logo.jpg'
            },
          ],
        });
      }
      if (request.url.path == '/api/events') {
        return _json({
          'success': true,
          'data': {'events': <Object>[]}
        });
      }
      return _json({'success': true, 'data': <String, Object?>{}});
    }));
    await _pump(tester,
        size: const Size(390, 2400),
        child: const InstitutionDetailScreen(institutionId: 'inst-1'));
    await tester.pump();
    // The opening is the drawing, never the logo file.
    final hero = find.byKey(const ValueKey('venue-cover-drawing'));
    expect(hero, findsOneWidget);
    expect(
      find.descendant(of: hero, matching: find.byType(KubusCachedImage)),
      findsNothing,
    );
    // Packet 3.1: the logo is the portrait; none is generated beside it.
    expect(
        find.byKey(const ValueKey('institution-profile-image')), findsNothing);
    final avatar = tester.widget<KubusCachedImage>(find.descendant(
      of: find.byKey(const ValueKey('institution-logo-mark')),
      matching: find.byType(KubusCachedImage),
    ));
    expect(avatar.fit, BoxFit.contain);
    expect(avatar.imageUrl, 'https://example.com/logo.jpg');
  });

  testWidgets('open on map passes the institution identity and coordinates',
      (tester) async {
    Widget? destination;
    String? route;
    final requests = MapDeepLinkProvider();
    addTearDown(requests.dispose);
    await _pump(
      tester,
      size: const Size(1440, 900),
      child: DesktopShellScope(
        pushScreen: (screen) => destination = screen,
        popScreen: () {},
        navigateToRoute: (value) => route = value,
        openNotifications: () {},
        openFunctionsPanel: (_, {Widget? content}) {},
        setFunctionsPanelContent: (_) {},
        closeFunctionsPanel: () {},
        canPop: true,
        child: ChangeNotifierProvider.value(
          value: requests,
          child: const InstitutionDetailScreen(institutionId: 'inst-1'),
        ),
      ),
    );
    await tester.pumpAndSettle();
    // The way to the map stands beside the address, as on an exhibition.
    final onMap = find.byKey(const ValueKey('institution-open-on-map'));
    final address = find.byKey(const ValueKey('institution-address'));
    expect(tester.getTopLeft(onMap).dx,
        closeTo(tester.getTopRight(address).dx + 21, 1));
    await tester.ensureVisible(onMap);
    await tester.tap(onMap);
    expect(route, '/explore');
    expect(destination, isNull);
    final target = requests.takeShellRequest()!.target;
    expect(target.subjectId, 'inst-1');
    expect(target.subjectType, 'institution');
    expect(target.preferredPosition?.latitude, 46.0511);
    expect(target.preferredPosition?.longitude, 14.5051);
    expect(requests.takeShellRequest(), isNull);
  });

  testWidgets('an institution without coordinates has no map action',
      (tester) async {
    BackendApiService().setHttpClient(MockClient((request) async {
      if (request.url.path == '/api/institutions') {
        return _json({
          'success': true,
          'institutions': [
            {..._institutionPayload(), 'latitude': 0, 'longitude': 0},
          ],
        });
      }
      return _json({
        'success': true,
        'data': {'events': <Object>[]},
      });
    }));
    await _pump(tester,
        size: const Size(390, 2400),
        child: const InstitutionDetailScreen(institutionId: 'inst-1'));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('institution-open-on-map')), findsNothing);
  });

  testWidgets(
      'embedded under a sub-screen with the same title: no second app bar',
      (tester) async {
    final renderErrors = await _pump(
      tester,
      size: const Size(1440, 900),
      child: _shell(
        const DesktopSubScreen(
          title: _institutionName,
          child: InstitutionDetailScreen(
            institutionId: 'inst-1',
            embedded: true,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(renderErrors, isEmpty);

    expect(find.text(_institutionName), findsOneWidget);
    expect(find.byType(AppBar), findsNothing);
  });

  testWidgets(
      'embedded under a differently labelled sub-screen: the body keeps the name',
      (tester) async {
    final renderErrors = await _pump(
      tester,
      size: const Size(1440, 900),
      child: _shell(
        const DesktopSubScreen(
          title: 'Institution',
          child: InstitutionDetailScreen(
            institutionId: 'inst-1',
            embedded: true,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(renderErrors, isEmpty);

    expect(
      find.descendant(
        of: find.byType(DesktopSubScreen),
        matching: find.text(_institutionName),
      ),
      findsOneWidget,
      reason: 'no header carries the name, so the body keeps it',
    );
  });
}
