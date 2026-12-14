import 'dart:convert';
import 'dart:async';
import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:art_kubus/community/community_composer_media.dart';
import 'package:art_kubus/l10n/app_localizations.dart';
import 'package:art_kubus/utils/kubus_color_roles.dart';
import 'package:art_kubus/widgets/common/kubus_icon.dart';
import 'package:art_kubus/widgets/community/community_composer_media_tray.dart';
import 'package:art_kubus/widgets/community/community_post_card.dart';
import 'package:art_kubus/widgets/community/community_post_media_carousel.dart';
import 'package:art_kubus/screens/community/community_screen.dart';
import 'package:art_kubus/screens/desktop/community/desktop_community_screen.dart';
import 'package:art_kubus/services/backend_api_service.dart';
import 'package:art_kubus/services/account_identity.dart';
import 'package:art_kubus/services/socket_service.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
// ignore: depend_on_referenced_packages
import 'package:image_picker_platform_interface/image_picker_platform_interface.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../support/product_surface_harness.dart';
import '../support/product_v5_qa_fixtures.dart';
import '../support/profile_image_http_fixture.dart';
import '../support/qa_font_loader.dart';

/// Opt-in screenshot QA of the real mobile Community composer.
///
/// ```
/// KUBUS_RUN_VISUAL_QA=1 flutter test test/qa/community_composer_visual_test.dart
/// ```
///
/// Authentication is the harness's ordinary `ProfileProvider.setCurrentUser`
/// seam. Only the platform image picker is faked. Output: output/qa/community-composer/.
class _FakePicker extends ImagePickerPlatform {
  _FakePicker(this.files);
  List<XFile> files;

  @override
  Future<List<XFile>> getMultiImageWithOptions({
    MultiImagePickerOptions options = const MultiImagePickerOptions(),
  }) async =>
      files;
}

Uint8List _fixture(int i) =>
    File('test/fixtures/community/photo-${i % 10}.png').readAsBytesSync();

// Image codec completion needs real async time, not just fake clock pumps.
Future<void> _decodePreviews(WidgetTester tester) async {
  final images = tester
      .widgetList<Image>(find.descendant(
        of: find.byType(CommunityComposerMediaTray),
        matching: find.byType(Image),
      ))
      .toList();
  await tester.runAsync(() async {
    for (final image in images) {
      final completer = Completer<void>();
      final stream = image.image.resolve(ImageConfiguration.empty);
      late ImageStreamListener listener;
      listener = ImageStreamListener((info, _) {
        stream.removeListener(listener);
        expect(info.image.width, 160);
        expect(info.image.height, 120);
        completer.complete();
      }, onError: (Object error, StackTrace? stack) {
        stream.removeListener(listener);
        completer.completeError(error, stack);
      });
      stream.addListener(listener);
      await completer.future;
    }
  });
  await tester.pump();
  for (final image in images) {
    final raw = find.descendant(
        of: find.byWidget(image), matching: find.byType(RawImage));
    expect(tester.widget<RawImage>(raw).image, isNotNull,
        reason: 'the decoded frame must reach the thumbnail');
    expect(image.fit, BoxFit.cover);
  }
}

Future<void> _shot(WidgetTester tester, String name) async {
  final strips = find.byType(ReorderableListView);
  if (strips.evaluate().isNotEmpty) {
    await tester.ensureVisible(strips.last);
    await tester.pump();
  }
  await _decodePreviews(tester);
  for (var i = 0; i < 4; i++) {
    await tester.pump(const Duration(milliseconds: 300));
  }
  final boundary = tester.binding.rootElement!.renderObject!;
  final layer = boundary.debugLayer! as OffsetLayer;
  await tester.runAsync(() async {
    final image = await layer.toImage(boundary.paintBounds);
    final data = await image.toByteData(format: ui.ImageByteFormat.png);
    File('output/qa/community-composer/$name.png')
        .writeAsBytesSync(data!.buffer.asUint8List());
  });
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final imageFixture = ProfileImageHttpFixture();
  var imageFixturePrepared = false;
  var mediaFixtureName = 'tall.png';
  if (Platform.environment['KUBUS_RUN_VISUAL_QA'] != '1') {
    test('composer visual QA is opt-in', () {},
        skip: 'Set KUBUS_RUN_VISUAL_QA=1 to generate screenshots.');
    return;
  }

  setUpAll(() async {
    await QaFontLoader.ensureLoaded();
    Directory('output/qa/community-composer').createSync(recursive: true);
  });
  final wallet = qaOwner().walletAddress;
  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{'wallet': wallet});
    String b64(Map<String, Object?> m) =>
        base64Url.encode(utf8.encode(jsonEncode(m))).replaceAll('=', '');
    BackendApiService().setAuthTokenForTesting(
      '${b64({'alg': 'none'})}.${b64({
            'walletAddress': wallet,
            'exp': 4102444800
          })}.sig',
    );
    BackendApiService().setHttpClient(MockClient((request) async {
      if (request.url.path == '/api/community/posts') {
        return http.Response(
            jsonEncode(<String, Object?>{
              'success': true,
              'data': <Map<String, Object?>>[
                <String, Object?>{
                  'id': 'qa-post-1',
                  'timestamp': '2026-12-09T10:00:00.000Z',
                  'content':
                      'The light finally reached the far wall at six. Worth the wait. SAMPLE',
                  'mediaUrls': <String>[
                    'https://api.kubus.site/$mediaFixtureName',
                  ],
                  'artwork': <String, Object?>{
                    'id': 'qa-artwork-1',
                    'title': 'Field of Light, Maja Novak',
                  },
                  'author': <String, Object?>{
                    'walletAddress':
                        '0x0000000000000000000000000000000000000002',
                    'name': 'Ana Kos',
                    'username': 'ana',
                  },
                  'stats': <String, Object?>{
                    'likes': 48,
                    'comments': 6,
                    'shares': 3,
                  },
                },
                <String, Object?>{
                  'id': 'qa-repost-2',
                  'postType': 'repost',
                  'timestamp': '2026-12-09T06:00:00.000Z',
                  'content': 'Worth the wait. SAMPLE',
                  'mediaUrls': <String>[],
                  'author': <String, Object?>{
                    'walletAddress': wallet,
                    'name': 'Luka Zupan',
                    'username': 'luka',
                  },
                  'stats': <String, Object?>{'likes': 8, 'comments': 2},
                  'originalPost': <String, Object?>{
                    'id': 'qa-original-2',
                    'timestamp': '2026-12-09T05:00:00.000Z',
                    'content': 'A quiet morning at the studio.',
                    'mediaUrls': <String>[],
                    'author': <String, Object?>{
                      'walletAddress':
                          '0x0000000000000000000000000000000000000003',
                      'name': 'Ana Kos',
                      'username': 'ana',
                    },
                  },
                },
              ],
            }),
            200,
            headers: <String, String>{'content-type': 'application/json'});
      }
      return http.Response(
          jsonEncode(<String, Object?>{
            'success': true,
            'data': <Object?>[],
          }),
          200,
          headers: <String, String>{'content-type': 'application/json'});
    }));
  });
  tearDown(() => BackendApiService().setAuthTokenForTesting(null));

  for (final scene in const [
    (
      name: 'desktop-1440-light-en',
      size: Size(1440, 1030),
      dark: false,
      lang: 'en',
      scale: 1.0
    ),
    (
      name: 'desktop-1440-dark-sl-x15',
      size: Size(1440, 1000),
      dark: true,
      lang: 'sl',
      scale: 1.5
    ),
    (
      name: 'mobile-390-light-en',
      size: Size(390, 1720),
      dark: false,
      lang: 'en',
      scale: 1.0
    ),
    (
      name: 'mobile-320-dark-sl',
      size: Size(320, 640),
      dark: true,
      lang: 'sl',
      scale: 1.0
    ),
    (
      name: 'mobile-390-textscale-15-light-en',
      size: Size(390, 844),
      dark: false,
      lang: 'en',
      scale: 1.5
    ),
  ]) {
    testWidgets('composer ${scene.name}', (tester) async {
      final desktop = scene.size.width > 1000;
      if (desktop) {
        // Keep account-scoped reads from the previous test's fake clock
        // out of this session, as in the routed Feed tests.
        AccountIdentity.resetForTesting();
        AccountIdentity.notifyListenersChanged();
        FlutterSecureStorage.setMockInitialValues(<String, String>{});
        BackendApiService().resetCredentialStoreForTesting();
        SocketService.debugDisableConnect = true;
        addTearDown(() => SocketService.debugDisableConnect = false);
      }
      if (!imageFixturePrepared) {
        await tester.runAsync(imageFixture.prepare);
        imageFixturePrepared = true;
      }
      final previousImageClient = debugNetworkImageHttpClientProvider;
      debugNetworkImageHttpClientProvider =
          () => imageFixture.createHttpClient(null);
      addTearDown(() {
        debugNetworkImageHttpClientProvider = previousImageClient;
      });
      mediaFixtureName = scene.size.width > 600 ? 'wide.png' : 'tall.png';
      final colors = List<int>.generate(11, (i) => i);
      final files = <XFile>[];
      for (var i = 0; i < colors.length; i++) {
        files.add(XFile.fromData(_fixture(i),
            path: 'photo-$i.png', mimeType: 'image/png'));
      }
      final picker = _FakePicker(files);
      ImagePickerPlatform.instance = picker;

      final previousFlutterErrorHandler = FlutterError.onError;
      final communitySurface =
          desktop ? const DesktopCommunityScreen() : const CommunityScreen();
      final errors = await pumpProductSurface(
        tester,
        child: Builder(
          builder: (context) => ColoredBox(
            color: KubusColorRoles.of(context).ground,
            child: communitySurface,
          ),
        ),
        size: scene.size,
        brightness: scene.dark ? Brightness.dark : Brightness.light,
        locale: Locale(scene.lang),
        textScale: scene.scale,
        signedInProfile: qaOwner(),
      );
      // The product-surface harness collects first-frame layout errors. Restore
      // the test binding before later assertions and async image decode work;
      // Flutter's test binding requires its handler to receive uncaught errors.
      FlutterError.onError = previousFlutterErrorHandler;
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(seconds: 1)),
      );
      await tester.pump();
      final loading = find.byWidgetPredicate(
        (widget) => widget.runtimeType.toString() == 'AppLoading',
      );
      for (var i = 0; i < 10 && loading.evaluate().isNotEmpty; i++) {
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 300)),
        );
        await tester.pump();
      }
      final expectedFeedPost =
          find.textContaining('The light finally reached the far wall');
      for (var i = 0; i < 30 && expectedFeedPost.evaluate().isEmpty; i++) {
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 100)),
        );
        await tester.pump();
      }
      // Avoid a secondary binding invariant failure if the bounded feed wait
      // fails: this global must be reset before throwing the useful assertion.
      debugNetworkImageHttpClientProvider = previousImageClient;
      expect(
        expectedFeedPost,
        findsOneWidget,
        reason: 'the seeded Community post must render before feed capture',
      );
      debugNetworkImageHttpClientProvider =
          () => imageFixture.createHttpClient(null);
      final mediaItems = find.byType(CommunityPostMediaCarousel);
      final caption = find.textContaining('The light finally reached').first;
      if (mediaItems.evaluate().isNotEmpty && caption.evaluate().isNotEmpty) {
        final card = find.byType(CommunityPostCard).first;
        final firstAction = find.descendant(
          of: card,
          matching: desktop
              ? find.byWidgetPredicate(
                  (w) => w is KubusIcon && w.glyph == KubusGlyph.like)
              : find.byIcon(Icons.favorite_border),
        );
        expect(
          tester.getTopLeft(mediaItems.first).dy,
          lessThan(tester.getTopLeft(firstAction).dy),
          reason: 'feed media precedes its interaction row',
        );
        expect(
          tester.getTopLeft(firstAction).dy,
          lessThan(tester.getTopLeft(caption).dy),
          reason: 'feed interactions precede the post caption',
        );
        // ignore: avoid_print
        print(
          'Community geometry ${scene.name}: card=${tester.getTopLeft(card)}+${tester.getSize(card)}, media=${tester.getTopLeft(mediaItems.first)}+${tester.getSize(mediaItems.first)}, caption=${tester.getTopLeft(caption)}+${tester.getSize(caption)}, firstAction=${tester.getTopLeft(firstAction)}',
        );
      }
      if (mediaItems.evaluate().isNotEmpty) {
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 300)),
        );
        await tester.pump();
        final decodedMedia = find.descendant(
          of: mediaItems.first,
          matching: find.byType(RawImage),
        );
        expect(decodedMedia, findsWidgets,
            reason: 'the synthetic media fixture must decode in the feed');
      }
      // ignore: avoid_print
      // ignore: avoid_print
      print(
          'Community fixture: loading=${loading.evaluate().isNotEmpty}, post=${find.textContaining('Worth the wait').evaluate().length}');
      await _shot(tester, '${scene.name}-01-feed');

      final l10n = lookupAppLocalizations(Locale(scene.lang));
      await tester.tap(desktop
          ? find.byTooltip(l10n.communityFabNewPost)
          : find.byType(FloatingActionButton).first);
      for (var i = 0; i < 6; i++) {
        await tester.pump(const Duration(milliseconds: 300));
      }
      await _shot(tester, '${scene.name}-02-composer-open');

      final add = desktop
          ? find.byTooltip(l10n.desktopCommunityComposerAddImageTooltip)
          : find.text(l10n.communityComposerMediaAddPhotos);
      if (desktop) expect(add, findsOneWidget);
      if (add.evaluate().isNotEmpty) {
        await tester.ensureVisible(add.first);
        await tester.tap(add.first);
        for (var i = 0; i < 6; i++) {
          await tester.pump(const Duration(milliseconds: 300));
        }
        await _shot(tester, '${scene.name}-03-ten-selected');
      }
      expect(errors, isEmpty, reason: 'no hidden layout/image errors');
      // ignore: avoid_print
      print('${scene.name}: render errors = ${errors.toSet().toList()}');
      // Flutter checks debug painting globals before test tear-down callbacks.
      // Restore this global here as well as in tear-down so the binding sees
      // its original provider when the test body completes.
      debugNetworkImageHttpClientProvider = previousImageClient;
      for (var round = 0; round < 3; round++) {
        SocketService().disconnect();
        for (var i = 0; i < 30; i++) {
          await tester.pump(const Duration(seconds: 1));
        }
      }
    }, timeout: const Timeout(Duration(seconds: 150)));
  }
  // The tray in every state the composer can show, on its own. Thumbnails are
  // generated colour swatches; videos use the tile's placeholder.
  for (final scene in const [
    (
      name: 'tray-390-light-en',
      width: 390.0,
      dark: false,
      lang: 'en',
      scale: 1.0
    ),
    (
      name: 'tray-320-dark-sl-x2',
      width: 320.0,
      dark: true,
      lang: 'sl',
      scale: 2.0
    ),
    (
      name: 'tray-1440-light-en',
      width: 1440.0,
      dark: false,
      lang: 'en',
      scale: 1.0
    ),
  ]) {
    testWidgets('tray ${scene.name}', (tester) async {
      Future<CommunityComposerPickedMedia> image(int i) async =>
          CommunityComposerPickedMedia(
            file: XFile.fromData(_fixture(i),
                path: 'photo-$i.png', mimeType: 'image/png'),
            kind: CommunityComposerMediaKind.image,
            imageBytes: _fixture(i),
          );
      CommunityComposerPickedMedia video(int i) => CommunityComposerPickedMedia(
            file: XFile.fromData(Uint8List.fromList([0, 0, 0]),
                path: 'clip-$i.mp4', mimeType: 'video/mp4'),
            kind: CommunityComposerMediaKind.video,
          );

      // A: ten items. Items 0-1 uploaded, 2 uploading, the rest pending. Locked.
      final sending = CommunityComposerMediaController();
      sending.add([
        for (var i = 0; i < 10; i++)
          i == 4 || i == 8 ? video(i) : await image(i),
      ]);
      final hold = Completer<String>();
      unawaited(sending.publish<void>(
        upload: (item, _) => item.name == 'photo-2.png'
            ? hold.future
            : Future.value('/u/${item.name}'),
        submit: (_) async {},
      ));
      // B: five items, the third upload failed. Unlocked.
      final failed = CommunityComposerMediaController();
      failed.add([for (var i = 0; i < 5; i++) await image(i)]);
      await failed
          .publish<void>(
            upload: (item, _) async => item.name == 'photo-2.png'
                ? throw StateError('failed')
                : '/u/${item.name}',
            submit: (_) async {},
          )
          .catchError((Object _) {});

      tester.view.physicalSize = Size(scene.width,
          scene.width == 1440 ? 1000 : (scene.scale > 1 ? 1100 : 844));
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(MaterialApp(
        theme: scene.dark ? ThemeData.dark() : ThemeData.light(),
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        locale: Locale(scene.lang),
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context)
              .copyWith(textScaler: TextScaler.linear(scene.scale)),
          child: child!,
        ),
        home: Scaffold(
          body: Padding(
            padding: const EdgeInsets.all(24),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                CommunityComposerMediaTray(
                    controller: sending, onAddPhotos: () {}, onAddVideo: () {}),
                const SizedBox(height: 32),
                CommunityComposerMediaTray(
                    controller: failed, onAddPhotos: () {}, onAddVideo: () {}),
              ],
            ),
          ),
        ),
      ));
      await _shot(tester, '${scene.name}-uploading-locked-and-failed');
      final l10n = lookupAppLocalizations(Locale(scene.lang));
      final failedTray = find.byType(CommunityComposerMediaTray).last;
      final first = failed.items.first;
      final second = failed.items[1];
      await tester.tap(find
          .descendant(
              of: failedTray,
              matching: find.byTooltip(l10n.communityComposerMediaMoveLater))
          .first);
      await tester.pump();
      expect(failed.items.first.id, second.id);
      final secondTile = find.descendant(
          of: failedTray, matching: find.byKey(ValueKey<String>(second.id)));
      final rendered = tester.widget<Image>(
          find.descendant(of: secondTile, matching: find.byType(Image)));
      expect((rendered.image as MemoryImage).bytes,
          orderedEquals(second.imageBytes!));
      await _shot(tester, '${scene.name}-reordered');
      await tester.tap(find.descendant(
          of: secondTile, matching: find.byTooltip(l10n.commonRemove)));
      await tester.pump();
      expect(failed.items.first.id, first.id);
      expect(failed.length, 4);
      await _shot(tester, '${scene.name}-removed');
      hold.complete('/u/photo-2.png');
      await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 50)));
    });
  }
}
