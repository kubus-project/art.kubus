import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:art_kubus/core/shell_routes.dart';
import 'package:art_kubus/l10n/app_localizations.dart';
import 'package:art_kubus/providers/activation_prompt_provider.dart';
import 'package:art_kubus/providers/community_art_discovery_provider.dart';
import 'package:art_kubus/providers/deferred_onboarding_provider.dart';
import 'package:art_kubus/providers/map_deep_link_provider.dart';
import 'package:art_kubus/providers/presence_provider.dart';
import 'package:art_kubus/providers/public_entity_takeover_provider.dart';
import 'package:art_kubus/screens/community/community_screen.dart';
import 'package:art_kubus/services/account_identity.dart';
import 'package:art_kubus/services/backend_api_service.dart';
import 'package:art_kubus/services/socket_service.dart';
import 'package:art_kubus/widgets/community/community_feed_header.dart';
import 'package:art_kubus/widgets/community/community_post_card.dart';
import 'package:art_kubus/widgets/community/contextual_contribution_card.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../support/product_surface_harness.dart';
import '../../support/qa_font_loader.dart';

/// The routed phone Feed with the real fonts (kubus squares, Sofia Sans, the
/// icon faces). This file loads them for itself only: the other routed Feed
/// tests keep the test font, so their measures do not move.
void main() {
  setUpAll(QaFontLoader.ensureLoaded);

  setUp(() {
    AccountIdentity.resetForTesting();
    AccountIdentity.notifyListenersChanged();
    FlutterSecureStorage.setMockInitialValues(<String, String>{});
    BackendApiService().resetCredentialStoreForTesting();
    SharedPreferences.setMockInitialValues(<String, Object>{});
    SocketService.debugDisableConnect = true;
  });

  tearDown(() => SocketService.debugDisableConnect = false);

  group(
      'contract 7.6: the routed Feed head ends above one third of 844 and '
      'content starts 34 px under it', () {
    // "A screen's title area stays under one third of a phone's height
    // (281 px of 844)." Measured from the top of the screen to the bottom of
    // the Feed head (title, composer line, sections, actions), as drawn on a
    // phone with the real fonts and 1x text.
    for (final width in <double>[390, 320]) {
      for (final locale in <Locale>[const Locale('en'), const Locale('sl')]) {
        testWidgets(
            '${locale.languageCode} at ${width.toInt()}x844: the head ends '
            'above 281', (tester) async {
          final errors = await _pumpFeed(
            tester,
            size: Size(width, 844),
            locale: locale,
          );
          final head = tester.getRect(find.byType(CommunityFeedHeader));
          final l10n = AppLocalizations.of(
              tester.element(find.byType(CommunityScreen)))!;
          final composer =
              tester.getRect(find.text(l10n.communityFeedComposerEntry));
          final lastSection = tester.getRect(find.text(l10n.communityArtTab));
          final lowest = [head.bottom, composer.bottom, lastSection.bottom]
              .reduce((a, b) => a > b ? a : b);
          debugPrint('feed head ${locale.languageCode} ${width.toInt()}: '
              'bottom ${lowest.toStringAsFixed(1)}');
          expect(lowest, lessThan(281),
              reason: 'head ${head.top}..${head.bottom}, composer '
                  '${composer.bottom}, sections ${lastSection.bottom}');
          // "Content starts 34 px under the lowest square or the lowest
          // corner element": the first content of the section is the
          // contribution entry.
          final content =
              tester.getRect(find.byType(ContextualContributionCard)).top;
          debugPrint('feed content ${locale.languageCode} ${width.toInt()}: '
              'gap ${(content - lowest).toStringAsFixed(1)}');
          expect(content - lowest, greaterThanOrEqualTo(34 - 0.01));
          expect(content - lowest, lessThan(35));
          expect(errors, isEmpty);
          await _close(tester);
        });
      }
    }
  });

  // Screenshots for review, written only when asked for:
  // KUBUS_FEED_VISUAL_OUTPUT=<folder> flutter test <this file>
  final output = Platform.environment['KUBUS_FEED_VISUAL_OUTPUT'];
  group('screenshots', () {
    for (final shot in <({
      String name,
      Size size,
      Locale locale,
      double textScale,
      Brightness brightness,
    })>[
      (
        name: 'feed-en-390x844-light',
        size: const Size(390, 844),
        locale: const Locale('en'),
        textScale: 1,
        brightness: Brightness.light,
      ),
      (
        name: 'feed-en-390x844-dark',
        size: const Size(390, 844),
        locale: const Locale('en'),
        textScale: 1,
        brightness: Brightness.dark,
      ),
      (
        name: 'feed-sl-320x844-light',
        size: const Size(320, 844),
        locale: const Locale('sl'),
        textScale: 1,
        brightness: Brightness.light,
      ),
      (
        name: 'feed-sl-390x844-light',
        size: const Size(390, 844),
        locale: const Locale('sl'),
        textScale: 1,
        brightness: Brightness.light,
      ),
      (
        name: 'feed-en-768x1024-light',
        size: const Size(768, 1024),
        locale: const Locale('en'),
        textScale: 1,
        brightness: Brightness.light,
      ),
    ]) {
      testWidgets(shot.name, (tester) async {
        final errors = await _pumpFeed(
          tester,
          size: shot.size,
          locale: shot.locale,
          textScale: shot.textScale,
          brightness: shot.brightness,
          posts: _posts(),
        );
        expect(find.byType(CommunityPostCard), findsWidgets);
        final bytes = await _capture(tester);
        final dir = Directory(output!)..createSync(recursive: true);
        File('${dir.path}/${shot.name}.png').writeAsBytesSync(bytes);
        File('${dir.path}/${shot.name}.errors.txt')
            .writeAsStringSync(errors.join('\n'));
        await _close(tester);
      });
    }
  },
      skip: output == null || output.trim().isEmpty
          ? 'Set KUBUS_FEED_VISUAL_OUTPUT to write the Feed screenshots.'
          : false);
}

List<Map<String, dynamic>> _posts() {
  final now = DateTime.now().toUtc();
  return <Map<String, dynamic>>[
    <String, dynamic>{
      'id': 'shot-1',
      'authorId': 'user-1',
      'authorName': 'Ana Umetnica',
      'content': 'The light finally reached the far wall at six. '
          'Worth the wait.',
      'createdAt': now.subtract(const Duration(hours: 2)).toIso8601String(),
      'likeCount': 24,
      'commentCount': 3,
      'shareCount': 2,
      'tags': <String>['mural'],
      'location': <String, dynamic>{
        'name': 'Cukrarna',
        'lat': 46.0517,
        'lng': 14.5131,
      },
    },
    <String, dynamic>{
      'id': 'shot-2',
      'authorId': 'user-2',
      'authorName': 'Maja Novak',
      'content': 'Notes from the opening: three rooms, one river.',
      'createdAt': now.subtract(const Duration(hours: 5)).toIso8601String(),
      'likeCount': 7,
      'commentCount': 0,
    },
  ];
}

Future<List<String>> _pumpFeed(
  WidgetTester tester, {
  required Size size,
  Locale locale = const Locale('en'),
  double textScale = 1,
  Brightness brightness = Brightness.light,
  List<Map<String, dynamic>> posts = const <Map<String, dynamic>>[],
}) async {
  BackendApiService().setHttpClient(MockClient((request) async {
    if (request.method == 'GET' && request.url.path == '/api/community/posts') {
      return http.Response(
        jsonEncode(<String, dynamic>{'success': true, 'data': posts}),
        200,
        headers: const {'content-type': 'application/json'},
      );
    }
    return http.Response('{}', 404);
  }));
  addTearDown(() => BackendApiService().setHttpClient(http.Client()));
  final handler = FlutterError.onError;
  final errors = await pumpProductSurface(
    tester,
    child: Builder(builder: ShellRoutes.builders[ShellRoutes.community]!),
    size: size,
    locale: locale,
    textScale: textScale,
    brightness: brightness,
    extraProviders: [
      ChangeNotifierProvider(create: (_) => CommunityArtDiscoveryProvider()),
      ChangeNotifierProvider(create: (_) => DeferredOnboardingProvider()),
      ChangeNotifierProvider(create: (_) => PresenceProvider()),
      ChangeNotifierProvider(create: (_) => MapDeepLinkProvider()),
      ChangeNotifierProvider(create: (_) => ActivationPromptProvider()),
      ChangeNotifierProvider(create: (_) => PublicEntityTakeoverProvider()),
    ],
    settle: const Duration(milliseconds: 600),
  );
  FlutterError.onError = handler;
  // The fake client answers outside the test clock: let it land.
  for (var i = 0; i < 5; i++) {
    await tester
        .runAsync(() => Future<void>.delayed(const Duration(milliseconds: 20)));
    await tester.pump(const Duration(milliseconds: 100));
  }
  // Let the entrance animation finish.
  for (var i = 0; i < 10; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
  return errors;
}

Future<void> _close(WidgetTester tester) async {
  await tester.pump(const Duration(seconds: 1));
  await tester.pumpWidget(const SizedBox());
  await tester.pump(const Duration(seconds: 1));
}

Future<List<int>> _capture(WidgetTester tester) async {
  final boundary = tester.binding.rootElement!.renderObject!;
  final layer = boundary.debugLayer! as OffsetLayer;
  late final List<int> bytes;
  await tester.runAsync(() async {
    final image = await layer.toImage(boundary.paintBounds);
    final data = await image.toByteData(format: ui.ImageByteFormat.png);
    bytes = data!.buffer.asUint8List();
    image.dispose();
  });
  return bytes;
}
