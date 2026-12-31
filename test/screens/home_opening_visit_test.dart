import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:art_kubus/l10n/app_localizations.dart';
import 'package:art_kubus/screens/home_screen.dart';
import 'package:art_kubus/services/account_identity.dart';
import 'package:art_kubus/services/backend_api_service.dart';
import 'package:art_kubus/services/block_list_service.dart';
import 'package:art_kubus/services/http_client_factory.dart';
import 'package:art_kubus/services/public_fallback_service.dart';
import 'package:art_kubus/widgets/common/kubus_square_title.dart';
import 'package:art_kubus/widgets/home/desktop_home_opening.dart';
import 'package:art_kubus/widgets/home/home_opening.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../support/product_surface_harness.dart';

/// What opens Home is chosen in the admin console. Home waits a short while
/// for it, decides once, and never pushes down or replaces what is shown.
void main() {
  const headers = <String, String>{'content-type': 'application/json'};

  http.Response rails(Map<String, Object?>? opening) => http.Response(
        jsonEncode(<String, Object?>{
          'success': true,
          'data': <String, Object?>{
            'locale': 'en',
            'rails': <Object?>[],
            'opening': opening,
          },
        }),
        200,
        headers: headers,
      );
  const mural = <String, Object?>{
    'entityType': 'artwork',
    'id': 'mural-1',
    'title': 'Fi de funció',
    'imageUrl': 'https://example.invalid/mural.jpg',
    'imageWidth': 1200,
    'imageHeight': 900,
    'category': 'mural',
    'artistName': 'Elisa Capdevila',
    'place': <String, Object?>{'town': 'Barcelona', 'country': 'Spain'},
  };

  final near =
      find.byWidgetPredicate((w) => w is KubusSquareTitle && w.title == 'Near');
  final chosen = find.byType(HomePhoneOpening);

  // A device whose location is off answers at once. Without an answer the
  // question of one test would still stand in the next one.
  const place = MethodChannel('flutter.baseflow.com/geolocator');
  setUp(() => TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
      .setMockMethodCallHandler(place, (_) async => false));
  tearDown(() => TestDefaultBinaryMessengerBinding
      .instance.defaultBinaryMessenger
      .setMockMethodCallHandler(place, null));

  Future<Completer<http.Response>> pumpHome(
    WidgetTester tester, {
    HomeDesktopActions? desktop,
    Size size = const Size(390, 2400),
    ValueNotifier<bool>? inFront,
    bool offline = false,
  }) async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    final answer = Completer<http.Response>();
    final api = BackendApiService();
    api.setHttpClient(MockClient((request) {
      if (request.url.path == '/api/public/home-rails') return answer.future;
      if (offline) throw const SocketException('Failed host lookup');
      return Future<http.Response>.value(
          http.Response('{"success":true,"data":[]}', 200, headers: headers));
    }));
    addTearDown(() => api.setHttpClient(createPlatformHttpClient()));
    final previous = FlutterError.onError;
    final home = HomeScreen(desktop: desktop);
    await pumpProductSurface(
      tester,
      size: size,
      settle: Duration.zero,
      child: inFront == null
          ? home
          : ValueListenableBuilder<bool>(
              valueListenable: inFront,
              builder: (_, shown, __) =>
                  TickerMode(enabled: shown, child: home),
            ),
    );
    FlutterError.onError = previous;
    await tester.pump();
    return answer;
  }

  HomeDesktopActions wide() => HomeDesktopActions(
        panels: (_, __) => const SizedBox.shrink(),
        onMetric: (_) {},
        onActivity: () {},
        onNotifications: () {},
        onRefresh: () {},
        onRail: (_) async {},
        onSearch: (_) {},
        leadCandidates: <HomeDesktopLead>[
          HomeDesktopLead(
            id: 'viewed-1',
            title: 'Most viewed',
            kindLabel: 'Sculpture',
            onOpen: () {},
          ),
        ],
      );

  Future<void> settle(WidgetTester tester) async {
    for (var i = 0; i < 4; i++) {
      await tester.pump(const Duration(milliseconds: 50));
    }
  }

  Future<void> leave(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump(const Duration(seconds: 60));
  }

  testWidgets('the chosen record opens the first visit, above the sections',
      (tester) async {
    final answer = await pumpHome(tester);
    // Nothing is shown that would have to move.
    expect(near, findsNothing);
    expect(chosen, findsNothing);

    answer.complete(rails(mural));
    await settle(tester);

    expect(chosen, findsOneWidget);
    expect(find.text('Fi de funció'), findsOneWidget);
    expect(find.text('Mural · Barcelona'), findsOneWidget);
    expect(tester.getTopLeft(chosen).dy, lessThan(tester.getTopLeft(near).dy));
    await leave(tester);
  });

  testWidgets('without a choice Home is what it was', (tester) async {
    final answer = await pumpHome(tester);
    answer.complete(rails(null));
    await settle(tester);

    expect(near, findsOneWidget);
    expect(chosen, findsNothing);
    await leave(tester);
  });

  testWidgets('a read that fails does not keep Home waiting', (tester) async {
    final answer = await pumpHome(tester);
    answer.complete(http.Response('{"success":false}', 404, headers: headers));
    await settle(tester);

    expect(near, findsOneWidget);
    expect(chosen, findsNothing);
    await leave(tester);
  });

  testWidgets('without a network Home says so at once', (tester) async {
    final answer = await pumpHome(tester, offline: true);
    answer.completeError(const SocketException('Failed host lookup'));
    await settle(tester);

    final l10n = AppLocalizations.of(tester.element(find.byType(HomeScreen)))!;
    expect(find.text(l10n.commonOffline), findsOneWidget);
    expect(find.text(l10n.commonDidNotLoad), findsNothing);
    expect(chosen, findsNothing);
    await leave(tester);
    // The app goes on looking for the network after the page is gone.
    await PublicFallbackService().resetForTesting();
  });

  testWidgets('a late answer moves nothing and opens the next visit',
      (tester) async {
    final inFront = ValueNotifier<bool>(true);
    addTearDown(inFront.dispose);
    final answer = await pumpHome(tester, inFront: inFront);
    await tester.pump(const Duration(milliseconds: 2100));
    await tester.pump();
    expect(near, findsOneWidget);
    final top = tester.getTopLeft(near).dy;

    answer.complete(rails(mural));
    await settle(tester);
    expect(chosen, findsNothing);
    expect(tester.getTopLeft(near).dy, top);

    inFront.value = false;
    await tester.pump();
    inFront.value = true;
    await settle(tester);
    expect(chosen, findsOneWidget);
    await leave(tester);
  });

  for (final blocked in const <bool>[true, false]) {
    testWidgets(
        'another account sees a chosen person only once its block list is '
        'read (blocked: $blocked)', (tester) async {
      final blocks = BlockListService();
      final list = Completer<Set<String>>();
      AccountIdentity.setAccountKey('');
      blocks.setReadAccountSetOverrideForTesting((_) => list.future);
      addTearDown(() {
        blocks.setReadAccountSetOverrideForTesting(null);
        AccountIdentity.setAccountKey('');
      });
      final inFront = ValueNotifier<bool>(true);
      addTearDown(inFront.dispose);
      final answer = await pumpHome(tester, inFront: inFront);
      answer.complete(rails(const <String, Object?>{
        'entityType': 'profile',
        'id': 'person-1',
        'title': 'Maja Hrovat',
        'username': 'maja',
        'imageUrl': 'https://example.invalid/maja.jpg',
        'imageKind': 'cover',
      }));
      await settle(tester);
      expect(chosen, findsOneWidget);

      AccountIdentity.setAccountKey('reader-b');
      AccountIdentity.notifyListenersChanged();
      inFront.value = false;
      await tester.pump();
      inFront.value = true;
      await settle(tester);
      expect(chosen, findsNothing);

      list.complete(<String>{if (blocked) 'person-1'});
      await settle(tester);
      expect(chosen, blocked ? findsNothing : findsOneWidget);
      await leave(tester);
    });
  }

  testWidgets(
      'a block list that comes late after a change of account moves nothing '
      'and opens the next visit', (tester) async {
    final blocks = BlockListService();
    final list = Completer<Set<String>>();
    AccountIdentity.setAccountKey('');
    blocks.setReadAccountSetOverrideForTesting((_) => list.future);
    addTearDown(() {
      blocks.setReadAccountSetOverrideForTesting(null);
      AccountIdentity.setAccountKey('');
    });
    final inFront = ValueNotifier<bool>(true);
    addTearDown(inFront.dispose);
    final answer = await pumpHome(tester, inFront: inFront);
    answer.complete(rails(const <String, Object?>{
      'entityType': 'profile',
      'id': 'person-1',
      'title': 'Maja Hrovat',
      'username': 'maja',
      'imageUrl': 'https://example.invalid/maja.jpg',
      'imageKind': 'cover',
    }));
    await settle(tester);
    expect(chosen, findsOneWidget);

    AccountIdentity.setAccountKey('reader-b');
    AccountIdentity.notifyListenersChanged();
    Future<void> comeBack() async {
      inFront.value = false;
      await tester.pump();
      inFront.value = true;
      await settle(tester);
    }

    await comeBack();
    expect(chosen, findsNothing);
    await tester.pump(const Duration(milliseconds: 2100));
    await tester.pump();
    expect(near, findsOneWidget);
    final top = tester.getTopLeft(near).dy;

    list.complete(<String>{});
    await settle(tester);
    expect(chosen, findsNothing);
    expect(tester.getTopLeft(near).dy, top);

    await comeBack();
    expect(chosen, findsOneWidget);
    await leave(tester);
  });

  testWidgets('the wide page keeps its place until the choice is known',
      (tester) async {
    final answer = await pumpHome(
      tester,
      size: const Size(1440, 900),
      desktop: wide(),
    );
    expect(find.text('Most viewed'), findsNothing);

    answer.complete(rails(mural));
    await settle(tester);
    expect(find.text('Fi de funció'), findsOneWidget);
    expect(find.text('Most viewed'), findsNothing);
    await leave(tester);
  });

  testWidgets('without a choice the wide page opens with the most viewed work',
      (tester) async {
    final answer = await pumpHome(
      tester,
      size: const Size(1440, 900),
      desktop: wide(),
    );
    await tester.pump(const Duration(milliseconds: 2100));
    await tester.pump();
    expect(find.text('Most viewed'), findsOneWidget);

    // Shown once, it stays for this visit.
    answer.complete(rails(mural));
    await settle(tester);
    expect(find.text('Most viewed'), findsOneWidget);
    expect(find.text('Fi de funció'), findsNothing);
    await leave(tester);
  });
}
