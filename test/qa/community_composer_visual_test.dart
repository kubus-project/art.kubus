import 'dart:convert';
import 'dart:async';
import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:art_kubus/community/community_interactions.dart';
import 'package:art_kubus/l10n/app_localizations.dart';
import 'package:art_kubus/models/community_group.dart';
import 'package:art_kubus/providers/community_hub_provider.dart';
import 'package:art_kubus/utils/kubus_color_roles.dart';
import 'package:art_kubus/widgets/common/kubus_icon.dart';
import 'package:art_kubus/widgets/community/community_composer_media_tray.dart';
import 'package:art_kubus/widgets/community/community_composer_controls.dart';
import 'package:art_kubus/widgets/community/community_composer_layout.dart';
import 'package:art_kubus/widgets/community/community_post_card.dart';
import 'package:art_kubus/widgets/community/community_post_media_carousel.dart';
import 'package:art_kubus/screens/community/community_screen.dart';
import 'package:art_kubus/screens/community/group_feed_screen.dart';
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
import 'package:provider/provider.dart';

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
    expect(image.fit, BoxFit.contain,
        reason: 'R74 keeps a picked picture whole in the composer');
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

// The harness collects render errors by swapping FlutterError.onError. Put the
// binding's handler back at once, or a failing expect hangs to the timeout.
Future<List<String>> _pumpSurface(
  WidgetTester tester, {
  required Widget child,
  required Size size,
  required Brightness brightness,
  required Locale locale,
  double textScale = 1,
}) async {
  // The harness scales the home route only; pushed pages and sheets read the
  // platform's scale.
  tester.platformDispatcher.textScaleFactorTestValue = textScale;
  addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
  final handler = FlutterError.onError;
  final errors = await pumpProductSurface(
    tester,
    child: child,
    size: size,
    brightness: brightness,
    locale: locale,
    textScale: textScale,
    signedInProfile: qaOwner(),
  );
  FlutterError.onError = handler;
  addTearDown(() => FlutterError.onError = handler);
  return errors;
}

// The feed's read finishes in real time, not on the test clock.
Future<void> _awaitFeed(WidgetTester tester, Finder post) async {
  for (var i = 0; i < 40 && post.evaluate().isEmpty; i++) {
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 100)),
    );
    await tester.pump(const Duration(milliseconds: 100));
  }
  expect(post, findsOneWidget, reason: 'the seeded post must render');
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final imageFixture = ProfileImageHttpFixture();
  var imageFixturePrepared = false;
  var mediaFixtureName = 'tall.png';
  final legacyFrames = Platform.environment['KUBUS_RUN_VISUAL_QA'] == '1';
  if (!legacyFrames) {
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
    // Keep account-scoped reads left on an earlier test's fake clock out.
    AccountIdentity.resetForTesting();
    AccountIdentity.notifyListenersChanged();
    FlutterSecureStorage.setMockInitialValues(<String, String>{});
    BackendApiService().resetCredentialStoreForTesting();
    SocketService.debugDisableConnect = true;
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
      if (request.method == 'POST' && request.url.path == '/api/upload') {
        return http.Response(
            jsonEncode(<String, Object?>{
              'success': true,
              'data': <String, Object?>{
                'relativeUrl': '/uploads/profiles/posts/qa.png',
              },
            }),
            200,
            headers: <String, String>{'content-type': 'application/json'});
      }
      if (request.method == 'POST') {
        return http.Response(
            jsonEncode(<String, Object?>{'success': false}), 500,
            headers: <String, String>{'content-type': 'application/json'});
      }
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
  tearDown(() {
    BackendApiService().setAuthTokenForTesting(null);
    SocketService.debugDisableConnect = false;
  });

  if (legacyFrames) {
    for (final scene in const [
      (
        name: '390-light-en',
        size: Size(390, 844),
        dark: false,
        lang: 'en',
        scale: 1.0
      ),
      (
        name: '390-dark-sl',
        size: Size(390, 844),
        dark: true,
        lang: 'sl',
        scale: 1.0
      ),
      (
        name: '1440-light-en',
        size: Size(1440, 900),
        dark: false,
        lang: 'en',
        scale: 1.0
      ),
      (
        name: '1440-dark-sl',
        size: Size(1440, 900),
        dark: true,
        lang: 'sl',
        scale: 1.0
      ),
      (
        name: '320-dark-sl-x2',
        size: Size(320, 844),
        dark: true,
        lang: 'sl',
        scale: 2.0
      ),
    ]) {
      testWidgets('composer ${scene.name}', (tester) async {
        final desktop = scene.size.width > 1000;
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
        final colors = List<int>.generate(3, (i) => i);
        final files = <XFile>[];
        for (var i = 0; i < colors.length; i++) {
          files.add(XFile.fromData(_fixture(i),
              path: 'photo-$i.png', mimeType: 'image/png'));
        }
        final picker = _FakePicker(files);
        ImagePickerPlatform.instance = picker;

        final communitySurface =
            desktop ? const DesktopCommunityScreen() : const CommunityScreen();
        final errors = await _pumpSurface(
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
        );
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
        await _awaitFeed(tester, expectedFeedPost);
        // Also restored here, before anything else can fail.
        debugNetworkImageHttpClientProvider = previousImageClient;
        debugNetworkImageHttpClientProvider =
            () => imageFixture.createHttpClient(null);
        final mediaItems = find.byType(CommunityPostMediaCarousel);
        final caption = find.textContaining('The light finally reached').first;
        if (mediaItems.evaluate().isNotEmpty && caption.evaluate().isNotEmpty) {
          final card = find.byType(CommunityPostCard).first;
          final firstAction = find.descendant(
            of: card,
            matching: find.byWidgetPredicate(
              (w) => w is KubusIcon && w.glyph == KubusGlyph.like,
              description: 'KubusGlyph.like',
            ),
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
              reason: 'the seeded post picture must decode in the feed');
        }
        // ignore: avoid_print
        // ignore: avoid_print
        print(
            'Community fixture: loading=${loading.evaluate().isNotEmpty}, post=${find.textContaining('Worth the wait').evaluate().length}');
        await _shot(tester, 's5r-${scene.name}-feed');

        final l10n = lookupAppLocalizations(Locale(scene.lang));
        if (desktop) {
          final inlineEntry = find.text(l10n.communityFeedComposerEntry).first;
          if (inlineEntry.evaluate().isNotEmpty) {
            await tester.ensureVisible(inlineEntry);
            await tester.tap(inlineEntry);
            for (var i = 0; i < 6; i++) {
              await tester.pump(const Duration(milliseconds: 300));
            }
            await _shot(tester, 's5r-${scene.name}-desktop-inline-empty');
          }
        }
        // The phone Feed's "+" replaced the floating button.
        await tester.tap(find.byTooltip(l10n.communityFabNewPost));
        for (var i = 0; i < 6; i++) {
          await tester.pump(const Duration(milliseconds: 300));
        }
        await _shot(
          tester,
          's5r-${scene.name}-${desktop ? 'desktop-dialog' : 'phone-page'}-empty',
        );

        final composerText = find
            .descendant(
              of: find.byType(CommunityComposerFormBody).last,
              matching: find.byType(EditableText),
            )
            .first;
        await tester.ensureVisible(composerText);
        await tester.enterText(
            composerText, 'A small note about the work and the light.');
        await tester.pump();

        final add = find.byTooltip(l10n.communityComposerMediaAddPhotos).last;
        if (desktop) expect(add, findsWidgets);
        if (add.evaluate().isNotEmpty) {
          await tester.ensureVisible(add.first);
          await tester.tap(add.first);
          for (var i = 0; i < 6; i++) {
            await tester.pump(const Duration(milliseconds: 300));
          }
          await _shot(
            tester,
            's5r-${scene.name}-${desktop ? 'desktop-dialog' : 'phone-page'}-three-picked',
          );
          final hub = Provider.of<CommunityHubProvider>(
            tester.element(find.byType(CommunityComposerFormBody).last),
            listen: false,
          );
          hub.setDraftSubject(type: 'artwork', id: 'qa-artwork-1');
          hub.setDraftArtwork(const CommunityArtworkReference(
            id: 'qa-artwork-1',
            title: 'Field of Light',
          ));
          hub.setDraftLocation(null, label: 'Ljubljana, Slovenia');
          hub.addTag('riverlight');
          await tester.pump();
          await _shot(
            tester,
            's5r-${scene.name}-${desktop ? 'desktop-dialog' : 'phone-page'}-subject-location-tags',
          );
          final send = find
              .byKey(
                const ValueKey<String>('community_composer_submit'),
              )
              .last;
          await tester.ensureVisible(send);
          await tester.pumpAndSettle();
          await tester.tap(send);
          for (var i = 0; i < 10; i++) {
            await tester.pump(const Duration(milliseconds: 300));
          }
          // In a wide window the open inline form behind the dialog shares
          // the draft, so it says the same.
          expect(
              find.descendant(
                  of: find.byType(CommunityComposerFormBody).last,
                  matching: find.text(l10n.communityComposerSendFailedInline)),
              findsOneWidget);
          await _shot(
            tester,
            's5r-${scene.name}-${desktop ? 'desktop-dialog' : 'phone-page'}-failed-send',
          );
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

    for (final scene in const [
      (name: '1440-light-en', dark: false, lang: 'en'),
      (name: '1440-dark-sl', dark: true, lang: 'sl'),
    ]) {
      testWidgets('R74 real desktop inline ${scene.name}', (tester) async {
        if (!imageFixturePrepared) {
          await tester.runAsync(imageFixture.prepare);
          imageFixturePrepared = true;
        }
        final previousPicker = ImagePickerPlatform.instance;
        ImagePickerPlatform.instance = _FakePicker([
          for (var index = 0; index < 3; index++)
            XFile.fromData(
              _fixture(index),
              path: 'inline-photo-$index.png',
              mimeType: 'image/png',
            ),
        ]);
        addTearDown(() => ImagePickerPlatform.instance = previousPicker);
        final previousImageClient = debugNetworkImageHttpClientProvider;
        debugNetworkImageHttpClientProvider =
            () => imageFixture.createHttpClient(null);
        addTearDown(
            () => debugNetworkImageHttpClientProvider = previousImageClient);
        SocketService.debugDisableConnect = true;
        addTearDown(() => SocketService.debugDisableConnect = false);

        final errors = await _pumpSurface(
          tester,
          child: const DesktopCommunityScreen(),
          size: const Size(1440, 900),
          brightness: scene.dark ? Brightness.dark : Brightness.light,
          locale: Locale(scene.lang),
        );
        final l10n = lookupAppLocalizations(Locale(scene.lang));
        final entry = find.text(l10n.communityFeedComposerEntry).first;
        await tester.ensureVisible(entry);
        await tester.tap(entry);
        for (var i = 0; i < 8; i++) {
          await tester.pump(const Duration(milliseconds: 300));
        }
        expect(find.byType(CommunityComposerFormBody), findsOneWidget);
        await _shot(tester, 's5r-desktop-inline-${scene.name}-empty');

        final field = find
            .descendant(
              of: find.byType(CommunityComposerTextField),
              matching: find.byType(EditableText),
            )
            .first;
        await tester.enterText(
            field, 'A small note about the work and the light.');
        await tester.tap(find.byTooltip(l10n.communityComposerMediaAddPhotos));
        for (var i = 0; i < 8; i++) {
          await tester.pump(const Duration(milliseconds: 300));
        }
        await _shot(
            tester, 's5r-desktop-inline-${scene.name}-words-three-pictures');

        final hub = Provider.of<CommunityHubProvider>(
          tester.element(find.byType(CommunityComposerFormBody)),
          listen: false,
        );
        hub.setDraftSubject(type: 'artwork', id: 'qa-artwork-1');
        hub.setDraftArtwork(const CommunityArtworkReference(
          id: 'qa-artwork-1',
          title: 'Field of Light',
        ));
        hub.setDraftLocation(null, label: 'Ljubljana, Slovenia');
        hub.addTag('riverlight');
        await tester.pump();
        await _shot(
            tester, 's5r-desktop-inline-${scene.name}-subject-location-tags');

        await tester.tap(find.byKey(
          const ValueKey<String>('community_composer_submit'),
        ));
        for (var i = 0; i < 12; i++) {
          await tester.pump(const Duration(milliseconds: 300));
        }
        expect(
            find.text(l10n.communityComposerSendFailedInline), findsOneWidget);
        await _shot(tester, 's5r-desktop-inline-${scene.name}-failed-send');
        expect(errors, isEmpty);
        debugNetworkImageHttpClientProvider = previousImageClient;
      }, timeout: const Timeout(Duration(seconds: 180)));
    }

    for (final scene in const [
      (
        name: '390-light-en',
        size: Size(390, 844),
        dark: false,
        lang: 'en',
        scale: 1.0
      ),
      (
        name: '390-dark-sl',
        size: Size(390, 844),
        dark: true,
        lang: 'sl',
        scale: 1.0
      ),
      (
        name: '1440-light-en',
        size: Size(1440, 900),
        dark: false,
        lang: 'en',
        scale: 1.0
      ),
      (
        name: '1440-dark-sl',
        size: Size(1440, 900),
        dark: true,
        lang: 'sl',
        scale: 1.0
      ),
      (
        name: '320-dark-sl-x2',
        size: Size(320, 844),
        dark: true,
        lang: 'sl',
        scale: 2.0
      ),
    ]) {
      testWidgets('R74 real group page ${scene.name}', (tester) async {
        final previousPicker = ImagePickerPlatform.instance;
        ImagePickerPlatform.instance = _FakePicker([
          for (var index = 0; index < 3; index++)
            XFile.fromData(
              _fixture(index),
              path: 'group-photo-$index.png',
              mimeType: 'image/png',
            ),
        ]);
        addTearDown(() => ImagePickerPlatform.instance = previousPicker);
        SocketService.debugDisableConnect = true;
        addTearDown(() => SocketService.debugDisableConnect = false);

        final errors = await _pumpSurface(
          tester,
          child: const GroupFeedScreen(
            group: CommunityGroupSummary(
              id: '22222222-2222-4222-8222-222222222222',
              name: 'Studio Circle',
              isPublic: true,
              ownerWallet: '0x0000000000000000000000000000000000000001',
              memberCount: 1,
              isMember: true,
              isOwner: true,
            ),
          ),
          size: scene.size,
          brightness: scene.dark ? Brightness.dark : Brightness.light,
          locale: Locale(scene.lang),
          textScale: scene.scale,
        );
        final l10n = lookupAppLocalizations(Locale(scene.lang));
        expect(find.byType(CommunityComposerFormBody), findsOneWidget);
        await _shot(tester, 's5r-group-page-${scene.name}-empty');

        final field = find
            .descendant(
              of: find.byType(CommunityComposerTextField),
              matching: find.byType(EditableText),
            )
            .first;
        await tester.ensureVisible(field);
        await tester.enterText(field, 'A small note from the group.');
        await tester.tap(find.byTooltip(l10n.communityComposerMediaAddPhotos));
        for (var i = 0; i < 8; i++) {
          await tester.pump(const Duration(milliseconds: 300));
        }
        await _shot(
            tester, 's5r-group-page-${scene.name}-words-three-pictures');

        final hub = Provider.of<CommunityHubProvider>(
          tester.element(find.byType(CommunityComposerFormBody)),
          listen: false,
        );
        hub.setDraftSubject(type: 'artwork', id: 'qa-artwork-1');
        hub.setDraftArtwork(const CommunityArtworkReference(
          id: 'qa-artwork-1',
          title: 'Field of Light',
        ));
        hub.setDraftLocation(null, label: 'Ljubljana, Slovenia');
        hub.addTag('riverlight');
        await tester.pump();
        await _shot(
            tester, 's5r-group-page-${scene.name}-subject-location-tags');

        final submit = find.byKey(
          const ValueKey<String>('community_composer_submit'),
        );
        await tester.ensureVisible(submit);
        await tester.pumpAndSettle();
        await tester.tap(submit);
        for (var i = 0; i < 12; i++) {
          await tester.pump(const Duration(milliseconds: 300));
        }
        expect(
            find.text(l10n.communityComposerSendFailedInline), findsOneWidget);
        await _shot(tester, 's5r-group-page-${scene.name}-failed-send');
        expect(errors, isEmpty);
      }, timeout: const Timeout(Duration(seconds: 180)));
    }

    for (final scene in const [
      (
        name: '390-light-en',
        size: Size(390, 844),
        dark: false,
        lang: 'en',
        scale: 1.0,
        desktop: false
      ),
      (
        name: '390-dark-sl',
        size: Size(390, 844),
        dark: true,
        lang: 'sl',
        scale: 1.0,
        desktop: false
      ),
      (
        name: '1440-light-en',
        size: Size(1440, 900),
        dark: false,
        lang: 'en',
        scale: 1.0,
        desktop: true
      ),
      (
        name: '1440-dark-sl',
        size: Size(1440, 900),
        dark: true,
        lang: 'sl',
        scale: 1.0,
        desktop: true
      ),
      (
        name: '320-dark-sl-x2',
        size: Size(320, 844),
        dark: true,
        lang: 'sl',
        scale: 2.0,
        desktop: false
      ),
    ]) {
      testWidgets(
          'R74 real ${scene.desktop ? 'desktop' : 'phone'} repost ${scene.name}',
          (tester) async {
        if (!imageFixturePrepared) {
          await tester.runAsync(imageFixture.prepare);
          imageFixturePrepared = true;
        }
        mediaFixtureName = scene.size.width > 600 ? 'wide.png' : 'tall.png';
        final previousImageClient = debugNetworkImageHttpClientProvider;
        debugNetworkImageHttpClientProvider =
            () => imageFixture.createHttpClient(null);
        addTearDown(
            () => debugNetworkImageHttpClientProvider = previousImageClient);
        SocketService.debugDisableConnect = true;
        addTearDown(() => SocketService.debugDisableConnect = false);

        final errors = await _pumpSurface(
          tester,
          child: scene.desktop
              ? const DesktopCommunityScreen()
              : const CommunityScreen(),
          size: scene.size,
          brightness: scene.dark ? Brightness.dark : Brightness.light,
          locale: Locale(scene.lang),
          textScale: scene.scale,
        );
        final l10n = lookupAppLocalizations(Locale(scene.lang));
        final sourcePost =
            find.textContaining('The light finally reached the far wall');
        await _awaitFeed(tester, sourcePost);
        final firstCard = find.byType(CommunityPostCard).first;
        final repost = find.descendant(
          of: firstCard,
          matching: find.byWidgetPredicate(
            (w) => w is KubusIcon && w.glyph == KubusGlyph.repost,
            description: 'KubusGlyph.repost',
          ),
        );
        await tester.ensureVisible(repost);
        await tester.pump(const Duration(milliseconds: 300));
        await tester.tap(repost);
        await tester.pump(const Duration(milliseconds: 300));
        if (scene.desktop) {
          await tester.tap(find.text(l10n.communityRepostWithCommentAction));
          await tester.pump(const Duration(milliseconds: 300));
        }
        expect(find.byType(CommunityComposerFormBody), findsOneWidget);
        final prefix = scene.desktop ? 'desktop-repost' : 'phone-repost';
        await _shot(tester, 's5r-$prefix-${scene.name}-empty');

        final field = find
            .descendant(
              of: find.byType(CommunityComposerTextField),
              matching: find.byType(EditableText),
            )
            .first;
        await tester.ensureVisible(field);
        await tester.enterText(
            field, 'A thought added to someone else’s post.');
        await tester.pump();
        await _shot(tester, 's5r-$prefix-${scene.name}-words');

        final send = find.byKey(
          const ValueKey<String>('community_composer_submit'),
        );
        await tester.ensureVisible(send);
        await tester.pumpAndSettle();
        await tester.tap(send);
        for (var i = 0; i < 10; i++) {
          await tester.pump(const Duration(milliseconds: 300));
        }
        expect(
            find.text(l10n.communityComposerSendFailedInline), findsOneWidget,
            reason: 'R74 says the retained repost draft once with Retry');
        await _shot(tester, 's5r-$prefix-${scene.name}-failed-send');
        expect(errors, isEmpty);
        debugNetworkImageHttpClientProvider = previousImageClient;
      }, timeout: const Timeout(Duration(seconds: 180)));
    }
  }
}
